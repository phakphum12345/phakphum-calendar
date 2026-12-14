from __future__ import annotations

import hashlib
import hmac
import io
import os
import shutil
import zipfile
from datetime import date, datetime
from pathlib import PurePosixPath
from typing import Any

import openpyxl
import pytesseract
from fastapi import Depends, FastAPI, Header, HTTPException, UploadFile
from PIL import Image, ImageOps, UnidentifiedImageError
from pytesseract import Output

SERVICE_VERSION = "0.1.0"
MAX_UPLOAD_BYTES = int(os.getenv("ROSTER_ANALYZER_MAX_UPLOAD_BYTES", str(20 * 1024 * 1024)))
MAX_WORKBOOK_CELLS = int(os.getenv("ROSTER_ANALYZER_MAX_WORKBOOK_CELLS", "250000"))
MAX_WORKBOOK_EXPANDED_BYTES = int(
    os.getenv("ROSTER_ANALYZER_MAX_WORKBOOK_EXPANDED_BYTES", str(150 * 1024 * 1024))
)
MAX_IMAGE_PIXELS = int(os.getenv("ROSTER_ANALYZER_MAX_IMAGE_PIXELS", "40000000"))
OCR_TIMEOUT_SECONDS = int(os.getenv("ROSTER_ANALYZER_OCR_TIMEOUT_SECONDS", "30"))
INTERNAL_TOKEN = os.getenv("ROSTER_ANALYZER_INTERNAL_TOKEN", "")

app = FastAPI(
    title="Shift Tools Roster Evidence Service",
    version=SERVICE_VERSION,
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)


def _require_internal_token(authorization: str | None = Header(default=None)) -> None:
    if not INTERNAL_TOKEN:
        raise HTTPException(status_code=503, detail="processing_service_not_configured")
    expected = f"Bearer {INTERNAL_TOKEN}"
    if authorization is None or not hmac.compare_digest(authorization, expected):
        raise HTTPException(status_code=401, detail="unauthorized")


def _json_value(value: Any) -> Any:
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, (str, int, float, bool)) or value is None:
        return value
    return str(value)


async def _read_bounded_upload(upload: UploadFile) -> bytes:
    contents = await upload.read(MAX_UPLOAD_BYTES + 1)
    if len(contents) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail="upload_too_large")
    if not contents:
        raise HTTPException(status_code=400, detail="empty_upload")
    return contents


def _fingerprint(contents: bytes) -> str:
    return hashlib.sha256(contents).hexdigest()


def _fill_color_evidence(cell: Any) -> dict[str, Any]:
    color = cell.fill.fgColor
    color_type = color.type
    rgb = color.rgb if color_type == "rgb" else None
    indexed = color.indexed if color_type == "indexed" else None
    theme = color.theme if color_type == "theme" else None
    tint = color.tint
    argb_value: int | None = None
    if isinstance(rgb, str):
        normalized = rgb.strip().lstrip("#")
        if len(normalized) == 6:
            normalized = "FF" + normalized
        if len(normalized) == 8:
            try:
                argb_value = int(normalized, 16)
            except ValueError:
                argb_value = None
    return {
        "type": color_type,
        "rgb": rgb,
        "indexed": indexed,
        "theme": theme,
        "tint": tint,
        "argb_value": argb_value,
    }


def _safe_filename(filename: str | None) -> str:
    return PurePosixPath((filename or "upload").replace("\\", "/")).name[:180]


def _validate_workbook_archive(contents: bytes) -> None:
    try:
        with zipfile.ZipFile(io.BytesIO(contents)) as archive:
            entries = archive.infolist()
            expanded_bytes = sum(entry.file_size for entry in entries)
            if len(entries) > 10_000 or expanded_bytes > MAX_WORKBOOK_EXPANDED_BYTES:
                raise HTTPException(status_code=413, detail="workbook_archive_limit_exceeded")
            if any(
                entry.file_size > 0
                and (entry.compress_size == 0 or entry.file_size / entry.compress_size > 1000)
                for entry in entries
            ):
                raise HTTPException(status_code=413, detail="workbook_compression_ratio_exceeded")
    except zipfile.BadZipFile as error:
        raise HTTPException(status_code=422, detail="invalid_workbook") from error


@app.get("/healthz")
def health() -> dict[str, str]:
    return {"status": "ok", "service": "roster-analyzer", "version": SERVICE_VERSION}


@app.get("/readyz")
def readiness() -> dict[str, Any]:
    if not shutil.which("tesseract"):
        raise HTTPException(status_code=503, detail="tesseract_not_installed")
    try:
        languages = sorted(pytesseract.get_languages(config=""))
    except pytesseract.TesseractNotFoundError as error:
        raise HTTPException(status_code=503, detail="tesseract_not_ready") from error
    missing = sorted({"tha", "eng"} - set(languages))
    if missing:
        raise HTTPException(
            status_code=503,
            detail={"code": "ocr_languages_missing", "languages": missing},
        )
    return {
        "status": "ready",
        "service": "roster-analyzer",
        "version": SERVICE_VERSION,
        "ocr_languages": ["tha", "eng"],
        "max_upload_bytes": MAX_UPLOAD_BYTES,
    }


@app.post("/internal/v1/inspect/workbook", dependencies=[Depends(_require_internal_token)])
async def inspect_workbook(upload: UploadFile) -> dict[str, Any]:
    filename = _safe_filename(upload.filename)
    suffix = PurePosixPath(filename).suffix.lower()
    if suffix not in {".xlsx", ".xlsm"}:
        raise HTTPException(status_code=415, detail="unsupported_workbook_type")

    contents = await _read_bounded_upload(upload)
    _validate_workbook_archive(contents)
    try:
        workbook = openpyxl.load_workbook(
            io.BytesIO(contents),
            read_only=False,
            data_only=False,
            keep_vba=suffix == ".xlsm",
        )
    except (
        ValueError,
        KeyError,
        OSError,
        EOFError,
        zipfile.BadZipFile,
        openpyxl.utils.exceptions.InvalidFileException,
    ) as error:
        raise HTTPException(status_code=422, detail="invalid_workbook") from error

    sheets: list[dict[str, Any]] = []
    total_cells = 0
    date_system = "1904" if workbook.epoch.year == 1904 else "1900"
    try:
        for worksheet in workbook.worksheets:
            row_count = worksheet.max_row or 0
            column_count = worksheet.max_column or 0
            total_cells += row_count * column_count
            if total_cells > MAX_WORKBOOK_CELLS:
                raise HTTPException(status_code=413, detail="workbook_cell_limit_exceeded")

            merged_anchors: dict[str, str] = {}
            for merged_range in worksheet.merged_cells.ranges:
                anchor = worksheet.cell(
                    row=merged_range.min_row,
                    column=merged_range.min_col,
                ).coordinate
                for row_index, column_index in merged_range.cells:
                    coordinate = worksheet.cell(
                        row=row_index,
                        column=column_index,
                    ).coordinate
                    merged_anchors[coordinate] = anchor

            cells: list[dict[str, Any]] = []
            for row in worksheet.iter_rows():
                for cell in row:
                    value = cell.value
                    is_merged = cell.coordinate in merged_anchors
                    if value is None and not is_merged:
                        continue
                    fill_color = _fill_color_evidence(cell)
                    cells.append(
                        {
                            "coordinate": cell.coordinate,
                            "row_index": cell.row - 1,
                            "column_index": cell.column - 1,
                            "raw_value": _json_value(value),
                            "data_type": cell.data_type,
                            "number_format": cell.number_format,
                            "background_color_value": fill_color["argb_value"],
                            "fill_color": fill_color,
                            "is_merged": is_merged,
                            "merged_anchor_coordinate": merged_anchors.get(cell.coordinate),
                        }
                    )

            hidden_rows = [
                int(index) - 1
                for index, dimension in worksheet.row_dimensions.items()
                if dimension.hidden
            ]
            hidden_columns = [
                key
                for key, dimension in worksheet.column_dimensions.items()
                if dimension.hidden
            ]
            sheets.append(
                {
                    "sheet_name": worksheet.title,
                    "sheet_state": worksheet.sheet_state,
                    "row_count": row_count,
                    "column_count": column_count,
                    "cells": cells,
                    "merged_ranges": sorted(str(item) for item in worksheet.merged_cells.ranges),
                    "hidden_row_indices": sorted(hidden_rows),
                    "hidden_column_ranges": sorted(hidden_columns),
                }
            )
    finally:
        workbook.close()

    return {
        "schema_version": "1.0",
        "source": {
            "filename": filename,
            "media_type": upload.content_type,
            "sha256": _fingerprint(contents),
            "byte_length": len(contents),
            "kind": "workbook",
        },
        "workbook": {"date_system": date_system, "sheet_count": len(sheets), "sheets": sheets},
        "processing": {
            "service_version": SERVICE_VERSION,
            "role": "source_evidence_extraction_only",
            "semantic_roster_interpretation": False,
        },
    }


@app.post("/internal/v1/inspect/image", dependencies=[Depends(_require_internal_token)])
async def inspect_image(upload: UploadFile) -> dict[str, Any]:
    filename = _safe_filename(upload.filename)
    contents = await _read_bounded_upload(upload)

    try:
        with Image.open(io.BytesIO(contents)) as source:
            source.verify()
        with Image.open(io.BytesIO(contents)) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as error:
        raise HTTPException(status_code=422, detail="invalid_image") from error

    width, height = image.size
    if width <= 0 or height <= 0 or width * height > MAX_IMAGE_PIXELS:
        raise HTTPException(status_code=413, detail="image_pixel_limit_exceeded")

    try:
        ocr = pytesseract.image_to_data(
            image,
            lang="tha+eng",
            config="--psm 6",
            output_type=Output.DICT,
            timeout=OCR_TIMEOUT_SECONDS,
        )
    except pytesseract.TesseractNotFoundError as error:
        raise HTTPException(status_code=503, detail="tesseract_not_ready") from error
    except pytesseract.TesseractError as error:
        raise HTTPException(status_code=422, detail="ocr_failed") from error
    except RuntimeError as error:
        raise HTTPException(status_code=504, detail="ocr_timeout") from error

    tokens: list[dict[str, Any]] = []
    line_tokens: dict[tuple[int, int, int, int], list[str]] = {}
    for index, raw_text in enumerate(ocr.get("text", [])):
        text = str(raw_text).strip()
        if not text:
            continue
        try:
            confidence = float(ocr["conf"][index])
        except (KeyError, TypeError, ValueError):
            confidence = -1.0
        token = {
            "text": text,
            "confidence": confidence,
            "box": {
                "left": int(ocr["left"][index]),
                "top": int(ocr["top"][index]),
                "width": int(ocr["width"][index]),
                "height": int(ocr["height"][index]),
            },
            "line": {
                "block": int(ocr["block_num"][index]),
                "paragraph": int(ocr["par_num"][index]),
                "line": int(ocr["line_num"][index]),
            },
        }
        tokens.append(token)
        line_key = (
            token["line"]["block"],
            token["line"]["paragraph"],
            token["line"]["line"],
            int(ocr["page_num"][index]),
        )
        line_tokens.setdefault(line_key, []).append(text)

    lines = [
        {"source_line_index": index, "text": " ".join(words)}
        for index, words in enumerate(line_tokens.values())
    ]
    return {
        "schema_version": "1.0",
        "source": {
            "filename": filename,
            "media_type": upload.content_type,
            "sha256": _fingerprint(contents),
            "byte_length": len(contents),
            "kind": "image",
            "width": width,
            "height": height,
        },
        "ocr": {
            "language": "tha+eng",
            "text": "\n".join(line["text"] for line in lines),
            "lines": lines,
            "tokens": tokens,
        },
        "processing": {
            "service_version": SERVICE_VERSION,
            "role": "ocr_evidence_extraction_only",
            "semantic_roster_interpretation": False,
            "source_coordinates_are_zero_based": True,
        },
    }
