# Python Roster Evidence Service

This is an **internal processing service**, not a second system of record. Laravel
remains the authenticated public API and owner of account, organization,
schedule, approval, compensation, audit, and durable business data.

## Responsibility boundary

- Flutter talks to Laravel using the existing Google ID-token authentication.
- Laravel authorizes the caller and, when integrated, forwards the upload to this
  service over a private service network using
  `ROSTER_ANALYZER_INTERNAL_TOKEN`.
- Python extracts workbook/image evidence and returns source-bound results.
- Laravel remains responsible for persistence, organization access, workflow,
  and the canonical schedule.
- The existing Flutter OCR and roster parser remain available. This service does
  not replace them and does not yet interpret extracted evidence into a trusted
  roster.

The first vertical slice provides:

- XLSX/XLSM workbook evidence: worksheet names, dimensions, non-empty cells,
  original A1 coordinates, zero-based row/column indexes, merged ranges, hidden
  rows/columns, cell data types and number formats.
- Thai/English image OCR using Tesseract with word confidence and pixel boxes.
- SHA-256 source fingerprints and explicit schema/service versions.
- Upload, workbook-cell, image-pixel and OCR-time limits.
- Fail-closed internal bearer authentication. If the internal token is missing,
  processing endpoints return 503; incorrect credentials return 401.
- No file persistence and no logging of source contents.

## Local development

Requires Python 3.12+, Tesseract 5 with Thai and English language data, and
system build support for Pillow where needed.

```bash
cd services/roster_analyzer
python -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
export ROSTER_ANALYZER_INTERNAL_TOKEN='local-only-change-me'
uvicorn app.main:app --host 127.0.0.1 --port 8080
```

- `GET /healthz`: process liveness.
- `GET /readyz`: verifies Tesseract and both `tha` / `eng` language packs.
- `POST /internal/v1/inspect/workbook`: multipart field `upload`, XLSX/XLSM.
- `POST /internal/v1/inspect/image`: multipart field `upload`, image.

Processing endpoints require `Authorization: Bearer <ROSTER_ANALYZER_INTERNAL_TOKEN>`.
Do not expose port 8080 publicly or place this token in Flutter build variables.
The production topology should put this service on a private network reachable
only by Laravel. Health endpoints expose no secrets or user data.

## Container

```bash
docker build -t shift-tools-roster-analyzer .
docker run --rm --network internal-services \
  -e ROSTER_ANALYZER_INTERNAL_TOKEN='replace-with-secret' \
  -p 127.0.0.1:8080:8080 shift-tools-roster-analyzer
```

For production, omit public port publishing and attach the container only to the
private application network. Store the token in the platform secret manager and
rotate it with a coordinated Laravel/Python deployment.

## Validation

```bash
ruff check .
pytest
```

## Explicit non-goals for this slice

- No public CORS surface or direct Flutter-to-Python credentials.
- No database, queue, user accounts, organization policies, or durable roster
  storage in Python.
- No automatic roster interpretation, correction, approval, or Calendar writes.
- No deletion or migration of the current Flutter parser/OCR paths.

The workbook extractor deliberately emits original worksheet coordinates rather than compacting blank rows or columns. OCR geometry remains in original image-pixel coordinates. These are evidence records, not trusted schedule assignments.

The next integration step is a Laravel authenticated proxy endpoint with
request-size enforcement, timeout handling, request correlation, and mocked
service contract tests. Only after that should Flutter receive a typed client
and a user-reviewed preview flow.
