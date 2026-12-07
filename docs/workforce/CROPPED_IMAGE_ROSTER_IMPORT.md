# Cropped image roster import

## Current flow

1. Open **Import Excel** and choose **Import ภาพ (คร็อป + OCR)**.
2. Select a roster screenshot from the device.
3. Crop the image to the table area; do not include unrelated page content.
4. OCR runs in the browser on Web (Tesseract.js) or on-device with Apple Vision on iOS 17+.
5. Review and correct the recognized text. Use `|` or Tab between columns; keep the date axis and employee labels visible in the crop.
6. Include at least two full dates, for example `01/12/2569` and `02/12/2569`, on one axis of the table.
7. Continue to the existing Grid review. Employee identity and shift-template matches still require review and explicit selection before the existing conditional Schedule save.

## Supported first-slice layouts

The adapter is available on Web and iOS 17+ and accepts two deterministic grid orientations:

- **Dates across columns:** the header row contains at least two full dates; the first column identifies employees; remaining cells contain original shift-code labels.
- **Dates down rows:** the first date column contains at least two full dates; a preceding header row identifies employees across the other columns; remaining cells contain original shift-code labels.

The parser preserves OCR row/column coordinates in assignment provenance. Thai Buddhist years are normalized to Gregorian dates. Original OCR codes are retained without translation and no shift times are inferred. Duplicate dates on either axis are blocking; if both axes appear to contain full dates, the parser refuses to guess and asks for a tighter crop or corrected OCR text.

Android and desktop OCR are not enabled in this first slice. The image adapter does not yet support multi-page screenshots, handwritten rosters, perspective correction, rotated multi-table pages, arbitrary merged/multi-level headers, or dates expressed only as day numbers. Use the existing XLSX/CSV/TSV/TXT import for supported structured files.

## Privacy and evidence

- The cropped image is processed in the app and is not uploaded to the roster backend.
- Web OCR loads Tesseract.js and the `tha+eng` language models from public CDNs; the cropped image bytes are processed by the browser worker and are not sent to the roster backend. iOS uses the local Vision framework with Thai and English language hints.
- The cropped image fingerprint is retained as import provenance. The source image is not modified.
- OCR output is untrusted input. The review screen and explicit per-assignment approval remain mandatory.
- This does not write back to the source workbook or Google Sheet.

## Tests

Run the deterministic text-to-grid adapter tests:

```bash
flutter test test/image_roster_grid_parser_test.dart
```

These tests cover horizontal and vertical grids, Thai Buddhist and ISO dates, tab/pipe-delimited text, source-coordinate preservation, duplicate-date rejection on either axis, ambiguous orientation rejection, and missing full dates. They do not prove OCR accuracy for arbitrary screenshots. Verify the actual crop/OCR engine on representative redacted screenshots in Web and iOS 17+ before enabling broader production claims.
