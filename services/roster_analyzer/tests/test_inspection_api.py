from __future__ import annotations

import io
from unittest.mock import patch

import openpyxl
import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.main import app

TOKEN = "test-internal-token"


@pytest.fixture
def client(monkeypatch: pytest.MonkeyPatch) -> TestClient:
    monkeypatch.setattr("app.main.INTERNAL_TOKEN", TOKEN)
    return TestClient(app)


def _workbook_bytes() -> bytes:
    workbook = openpyxl.Workbook()
    sheet = workbook.active
    sheet.title = "ตารางเวร"
    sheet["A1"] = "ชื่อ"
    sheet["A1"].fill = openpyxl.styles.PatternFill(
        fill_type="solid",
        fgColor="FFFFFF00",
    )
    sheet["C1"] = "วันที่"
    sheet["C2"] = "01/12/2569"
    sheet.merge_cells("A3:B3")
    sheet["A3"] = "แผนก"
    stream = io.BytesIO()
    workbook.save(stream)
    workbook.close()
    return stream.getvalue()


def _image_bytes() -> bytes:
    stream = io.BytesIO()
    Image.new("RGB", (80, 40), "white").save(stream, format="PNG")
    return stream.getvalue()


def test_health_is_public_and_reports_service_version(client: TestClient) -> None:
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.json()["service"] == "roster-analyzer"


def test_workbook_endpoint_fails_closed_without_internal_token(client: TestClient) -> None:
    response = client.post(
        "/internal/v1/inspect/workbook",
        files={"upload": ("roster.xlsx", _workbook_bytes())},
    )
    assert response.status_code == 401


def test_workbook_inspection_preserves_sheet_coordinates_and_merges(
    client: TestClient,
) -> None:
    response = client.post(
        "/internal/v1/inspect/workbook",
        headers={"Authorization": f"Bearer {TOKEN}"},
        files={
            "upload": (
                "roster.xlsx",
                _workbook_bytes(),
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            )
        },
    )
    assert response.status_code == 200
    payload = response.json()
    sheet = payload["workbook"]["sheets"][0]
    assert sheet["sheet_name"] == "ตารางเวร"
    assert sheet["cells"][1]["coordinate"] == "C1"
    assert sheet["cells"][1]["column_index"] == 2
    assert "A3:B3" in sheet["merged_ranges"]
    cells = {cell["coordinate"]: cell for cell in sheet["cells"]}
    assert cells["A1"]["background_color_value"] == 0xFFFFFF00
    assert cells["A1"]["fill_color"]["rgb"] == "FFFFFF00"
    assert cells["A3"]["is_merged"] is True
    assert cells["B3"]["raw_value"] is None
    assert cells["B3"]["merged_anchor_coordinate"] == "A3"
    assert payload["processing"]["semantic_roster_interpretation"] is False
    assert len(payload["source"]["sha256"]) == 64


def test_workbook_endpoint_rejects_unsupported_file_type(client: TestClient) -> None:
    response = client.post(
        "/internal/v1/inspect/workbook",
        headers={"Authorization": f"Bearer {TOKEN}"},
        files={"upload": ("roster.csv", b"a,b\n1,2", "text/csv")},
    )
    assert response.status_code == 415


def test_image_inspection_returns_ocr_tokens_with_source_geometry(
    client: TestClient,
) -> None:
    fake_data = {
        "text": ["เวร", "เช้า", ""],
        "conf": ["91.0", "82.0", "-1"],
        "left": [5, 30, 0],
        "top": [8, 8, 0],
        "width": [20, 25, 0],
        "height": [12, 12, 0],
        "block_num": [1, 1, 0],
        "par_num": [1, 1, 0],
        "line_num": [1, 1, 0],
        "page_num": [1, 1, 0],
    }
    with patch("app.main.pytesseract.image_to_data", return_value=fake_data):
        response = client.post(
            "/internal/v1/inspect/image",
            headers={"Authorization": f"Bearer {TOKEN}"},
            files={"upload": ("roster.png", _image_bytes(), "image/png")},
        )
    assert response.status_code == 200
    payload = response.json()
    assert payload["ocr"]["text"] == "เวร เช้า"
    assert payload["ocr"]["tokens"][0]["box"] == {
        "left": 5,
        "top": 8,
        "width": 20,
        "height": 12,
    }
    assert payload["processing"]["semantic_roster_interpretation"] is False


def test_image_endpoint_rejects_invalid_image(client: TestClient) -> None:
    response = client.post(
        "/internal/v1/inspect/image",
        headers={"Authorization": f"Bearer {TOKEN}"},
        files={"upload": ("roster.png", b"not an image", "image/png")},
    )
    assert response.status_code == 422
