# RI-05 — PDF text-layer and OCR fallback

## Purpose

PDF roster imports can originate from digitally generated documents or scanned pages. The importer should use embedded text when it is usable, but must retain the existing image OCR path for pages that have no usable text layer. A PDF page is never written directly into Schedule: extracted content continues through the existing Grid review, mapping, validation and explicit confirmation flow.

## Page extraction pipeline

1. The existing PDF rasterizer renders every source page and assigns its page index, page fingerprint and source-document fingerprint.
2. `PdfrxPdfRosterTextLayerExtractor` opens the same PDF bytes through PDFium and reads structured page text with fragment bounds.
3. A page uses the PDF text layer only when the page has non-empty text, at least one valid fragment, finite positive page dimensions, and a text-page aspect ratio within 0.02 of the rendered page.
4. If a page has no usable text, extraction fails for that page, or its geometry does not match the rendered page, that page alone uses the existing OCR recognizer. Other pages keep their own extraction method.
5. The review UI shows the extraction method and page-specific warnings. The resulting page inputs retain their original page index and fingerprint.

This is page-level hybrid extraction. It does not silently combine partial PDF text with OCR text from the same page; a page whose text layer is incomplete must be reviewed and can be corrected through the existing review workflow.

## Coordinate and provenance contract

- PDFium text fragment bounds are converted with the page-aware `PdfRect.toRect(page: page)` transform before normalization. This accounts for the PDF page coordinate system and page rotation.
- The normalized coordinate origin is top-left, with values in the inclusive 0..1 page range. Invalid, non-finite, empty or out-of-page rectangles are skipped with warnings.
- Fragment `start` and `end` refer to the trimmed fragment text's exact range in the page's `fullText`; they are not the original untrimmed range.
- Source observations carry the zero-based page index and coordinate-space label `pdf_page_<index>_normalized_top_left`.
- A text edit invalidates the original text geometry for that page. The original source and page fingerprints remain available for provenance and audit.

## Resource limits

The PDF text extractor defaults to:
- 20 MiB maximum source document size
- 40 pages maximum
- 500,000 characters per page and 5,000,000 characters per document
- 20,000 fragments per page and 100,000 fragments per document

The existing rasterizer retains its independent page, pixel and memory limits. A text-layer success does not bypass raster safety checks or review confirmation.

## Dependency constraint

The application pins `pdfrx 2.4.8` / `pdfrx_engine 0.4.7` for PDFium text extraction and geometry, `archive 4.4.0`, and `image 4.11.1`. The image 4.11.1 release corrects its Archive constraint to the 4.4.0 API level and uses `ZLibDecoder.decodeLazy`; Archive 4.1.0 does not expose that API and must not be used with the selected image package. Archive 4.4.0 also includes the ZIP64 compressed-size bounds fix for untrusted archives.

The old `excel 4.0.6` package uses Archive 3 APIs that were removed in Archive 4. The app therefore migrates all Excel imports and tests to `excel_ce 5.0.1`, a community-maintained MIT fork that supports Dart 3.12+, Archive 4 and XML 7. Its package publisher is unverified and adoption is lower than the original package; this is an explicit supply-chain tradeoff, not a security certification. The dependency security workflow and a dedicated security review are required before merge. The Excel CE API preserves the app's `Excel.decodeBytes`, typed cell values, styles, merged cells and number-format behavior.

The XLSX metadata reader only uses the in-memory ZIP API (`ZipDecoder.decodeBytes`, `Archive.files`, `ArchiveFile.content`); the Archive 3→4 migration renames the stream types and `decodeBuffer`, neither of which is used by the current XLSX reader. Existing XLSX reader tests construct archives with `Archive`, `ArchiveFile` and `ZipEncoder`, so the complete XLSX import and metadata suites remain mandatory CI acceptance for this dependency migration.

## Verification

The RI-05 tests cover:
- A generated two-page PDF with embedded text, distinct page dimensions and normalized fragment bounds. Real PDFium opening/text extraction runs in `integration_test/pdf_roster_text_layer_integration_test.dart` under the Linux app runner; the standard unit suite keeps only the PDFium-independent byte-limit test.
- Fragment start/end offsets against the original page full text.
- Text-layer extraction on a digital page and OCR fallback on a scanned/empty-text page.
- Page index, page fingerprint, extraction method and warning propagation.
- Text edits clearing the original page geometry.
- Existing PDF raster limits and error handling.

All exact-head CI checks and review must pass before this work is merged.