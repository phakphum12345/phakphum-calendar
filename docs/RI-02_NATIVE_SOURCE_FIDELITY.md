# RI-02 — Native Source Fidelity

## Purpose and boundary
Preserve the source workbook/document's actual structure and values before semantic interpretation. RI-02 is an ingestion and evidence-integrity workstream; it does not decide employee identity, shift meaning, or whether an item may be committed to Schedule.

## Required behavior
1. Preserve workbook package identity and source fingerprint, sheet order/name/state (visible, hidden, veryHidden), dimensions, cell coordinates, raw values, formulas, cached values when present, number formats, styles needed to interpret values, merged ranges, row/column hidden state, comments/notes metadata, hyperlinks, drawings, images, and relationships where supported.
2. Preserve original coordinates through normalization, crop, region split, merge, pagination and review. Every extracted item must retain a resolvable source locator: file fingerprint + sheet/page + cell/range or geometric bounds.
3. Represent unsupported or partially decoded OOXML constructs explicitly. Never silently discard a populated source area or reinterpret a formula as an empty cell without recording the limitation.
4. Support multiple sheets, blank spacer rows/columns, arbitrary merged and multi-level headers, mixed horizontal/vertical regions, tables embedded beside/above/below one another, and long or cross-year schedules without fixed template assumptions.
5. Keep formulas, formula cached values, displayed values and raw values distinct. Do not execute untrusted workbook formulas.
6. Treat drawing anchors and image relationships as source evidence only. Do not infer roster assignments from an image or comment unless a separately validated interpretation path establishes it.
7. Enforce file, decompression, XML depth/count, image pixel, memory and processing limits. Fail closed with a useful diagnostic when limits or malformed package structures are encountered.

## Acceptance criteria
- **AC-02.1 Source inventory:** every sheet and populated source region is accounted for; hidden sheets are included in inventory with visibility preserved.
- **AC-02.2 Cell fidelity:** test fixtures prove raw value, formula, cached/display value, type, style/format and source coordinate are not conflated.
- **AC-02.3 Structure fidelity:** merged ranges, multi-row headers, hidden rows/columns, blank gaps and drawing relationships are preserved or explicitly marked unsupported.
- **AC-02.4 Coordinate invariance:** transformations preserve a reversible mapping to original workbook coordinates; no post-crop or post-split coordinate is mislabeled as source coordinate.
- **AC-02.5 No silent loss:** every populated cell/region is classified as represented, intentionally excluded with reviewer decision, unsupported with reason, ambiguous, or unresolved.
- **AC-02.6 Safe failure:** malformed, oversized and adversarial workbooks terminate within configured bounds and never write directly to Schedule.
- **AC-02.7 Compatibility:** old persisted provenance remains readable or is migrated through a versioned, tested migration.

## Test matrix
| Area | Fixtures / scenario | Required assertion |
|---|---|---|
| Workbook package | multi-sheet, hidden/veryHidden, empty sheets | sheet inventory/order/state preserved |
| Values | string, number, date serial, formula, cached value, blank styled cell | raw/formula/cache/display kept distinct |
| Layout | merged, nested/multi-level headers, blank spacer rows/columns | ranges and source coordinates preserved |
| Drawings | empty and populated drawing containers, images, anchors | relationships retained; no unsupported inference |
| Mixed regions | horizontal + vertical + adjacent tables | independent region bounds and no cross-region coordinate collision |
| Long schedules | partial month, cross-year, 6+ months, Buddhist/Gregorian | source date evidence retained without inferred missing dates |
| Security | malformed ZIP/XML, ZIP64, huge image, decompression bomb | bounded fail-closed behavior |
| Regression | original and de-identified source corpus | same structural signatures and explicit known anomaly outcomes |

## Dependencies
- RI-01 source inventory, provenance model and parser adapters.
- RI-03 context-scoped region ownership for mixed tables.
- RI-04 review UX for unsupported/ambiguous source regions.
- RI-05/06 PDF/OCR page geometry and revision fingerprints for non-XLSX sources.
- Shared test corpus with private originals kept out of the repository; only permissioned, de-identified fixtures may be committed.

## Evidence and exit gate
Record exact fixture fingerprints, parser version, test command, commit SHA and per-case result. RI-02 is not accepted by unit tests alone: at least one permissioned representative source must pass the full intake → inventory → review evidence → canonical candidate → journal read-back path, with every source region accounted for. Live account or production dependencies must be recorded separately.

## Embedded-media OCR review isolation

A workbook image is not a worksheet coordinate grid. Each image occurrence must retain its own stable source identity composed from the workbook fingerprint, media package part/hash, worksheet, drawing part, relationship and anchor bounds. When one media binary is reused by multiple anchors or worksheets, OCR observations are duplicated as byte-free evidence per occurrence; the original image bytes remain one validated asset.

- A section may select only image occurrences whose worksheet identity exactly matches its source worksheet.
- OCR observations from different media occurrences must never be pooled into one layout candidate or one semantic date/employee/shift mapping.
- The selected occurrence identity is carried by each OCR observation, the confirmed section layout, and every assignment cell mapping, then retained in redacted journal provenance.
- Changing the selected image/anchor clears the section's selected observations, confirmed layout and cell-bound mappings. Ambiguous or unmatched worksheet anchors remain unavailable for OCR mapping; the UI must not fall back to another image.
- Reused media binaries are distinct review scopes per anchor even when the image bytes and coordinate space are identical.

Acceptance tests cover multi-anchor media reuse, per-worksheet section filtering, stable identity round-trip, and rejection of layout/mapping evidence that combines anchor identities. OCR remains observation-only until a reviewer confirms the semantic layout and assignment cell bounds.

