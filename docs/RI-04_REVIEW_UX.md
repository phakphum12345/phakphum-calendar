# RI-04 — Review UX, Confirmation and Accessibility

## Purpose and boundary
Make source interpretation inspectable and correctable before canonical Schedule persistence. Review is the authorization boundary between extracted candidates and committed assignments. A visually plausible preview is not approval.

## Required review experience
1. Show original source alongside extracted rows/cells, with sheet/page, coordinates, region and provenance available on demand.
2. Separate **readable source entries** from **convertible assignments**. Display converted, ambiguous, unsupported and unresolved counts and allow users to inspect each category.
3. Explain uncertainty and rejection reasons in plain Thai and English. Never hide low-confidence or unsupported populated entries.
4. Provide explicit include/exclude/resolve actions with a confirmation summary. Bulk actions must state their scope and preserve item-level decisions.
5. Before commit, show date, person, department, raw shift label, normalized shift, selected template/rule version and destination. Require explicit confirmation for canonical writes.
6. Invalidate stale review evidence when source fingerprint, page geometry, crop, region structure, date axis, selected observation or source text changes. Require fresh review for affected items.
7. Preserve decisions through navigation, app restart and supported offline operation; detect conflicts when the same draft changes elsewhere.
8. Do not require Google sign-in for personal local-file import. Authentication is separately required for account, organization, cloud or Calendar actions.

## Acceptance criteria
- **AC-04.1 Traceability:** every candidate can be opened at its original source location with provenance.
- **AC-04.2 Complete accounting:** all populated entries are visible in a classified inventory; no silent omission.
- **AC-04.3 Explainability:** uncertainty, unsupported reasons and context conflicts are actionable and understandable.
- **AC-04.4 Explicit approval:** no candidate writes to canonical Schedule or Calendar without a deliberate review/confirmation path.
- **AC-04.5 Stale evidence protection:** edits to text, crop, page geometry, region/date/person/shift mapping invalidate dependent evidence and block stale confirmation.
- **AC-04.6 Recovery:** draft decisions survive restart and recover safely from interrupted persistence; conflicts are explicit.
- **AC-04.7 Accessibility:** keyboard-only navigation, focus order, semantic labels, screen-reader announcements, contrast, scalable text and non-color status cues are tested.
- **AC-04.8 Responsive:** usable layouts for narrow mobile, tablet, desktop and browser zoom; no clipped actions or inaccessible overflow.
- **AC-04.9 Guest boundary:** personal import/review works without sign-in; protected cloud/organization/Calendar operations remain gated.
- **AC-04.10 Localization:** Thai and English labels, dates, errors and assistive text remain semantically equivalent.

## Test matrix
| Area | Scenario | Required assertion |
|---|---|---|
| Review inventory | mixed converted/ambiguous/unsupported entries | all source entries counted and inspectable |
| Source navigation | XLSX cell, PDF page, image crop | correct original source location and coordinates |
| Confirmation | include/exclude and bulk confirm | explicit scope and durable item decisions |
| Stale state | edit OCR text/crop/date/region/template | dependent evidence invalidated; commit blocked |
| Recovery | restart/offline/write interrupted | no lost or duplicated approval; conflict surfaced |
| Accessibility | keyboard, semantics, screen reader, contrast | actionable controls and announcements |
| Responsive | mobile/tablet/desktop/zoom | no clipped controls or hidden decisions |
| Guest mode | no OAuth personal import | local import/review works; cloud actions gated |
| Localization | Thai/English and Buddhist/Gregorian dates | equivalent meaning and correct formatting |

## Dependencies
- RI-02 provenance/source coordinate contract.
- RI-03 region/context graph and ambiguity classification.
- RI-05/06 page/crop geometry and revision invalidation.
- SCH commit API, durable drafts and conflict/recovery behavior.
- UX design system, localization resources and accessibility test tooling.

## Evidence and exit gate
Acceptance requires widget/integration tests for the full review → explicit confirm → canonical write → read-back path, plus accessibility and responsive checks on supported targets. Mock-only tests must be labeled; installed-app acceptance is recorded separately.
