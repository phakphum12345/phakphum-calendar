# Roster Import & Context Intelligence Specification

**Status:** Normative target contract; implementation and acceptance are tracked separately. This document does not claim that every capability below already exists.
**Version:** 1.0
**Prepared:** 2026-12-09
**Scope:** All roster import paths and all downstream Schedule creation, revision, reconciliation and recovery.
**Related:** [Roster Parser Reliability](ROSTER_PARSER_RELIABILITY_SPEC.md), [Grid Import Review Workflow](GRID_IMPORT_REVIEW_WORKFLOW.md), [Roster Intelligence Capability Matrix](ROSTER_INTELLIGENCE_CAPABILITY_MATRIX.md), [Roster Provenance and Reconciliation](ROSTER_PROVENANCE_AND_RECONCILIATION.md), [Master Work Index](REMAINING_WORK_INDEX.md), [E2E completion protocol](engineering/PROJECT_COMPLETION_PROTOCOL_E2E_ONEPASS.md).

---

## 1. Purpose and non-goals

The import system must understand rosters whose structure, terminology, date range, staff population and shift rules differ by unit, worksheet, region and time period. It must not force every source into one template.

The canonical unit of interpretation is a **Roster Context**: a bounded, independently reviewable body of roster evidence with its own source region, period, calendar convention, layout, staff identity rules, shift dictionary, validation policy and review state.

This specification covers discovery through durable Schedule commit and later source reconciliation. It applies equally to Excel, Google Sheets, images/camera/OCR, PDF and supported delimited or URL sources.

This specification does not require automatic interpretation of arbitrary or illegible input. When evidence is insufficient, the correct outcome is unresolved, blocked or human review—not fabricated dates, staff, shifts, cells or assignments.

## 2. Normative principles

The terms MUST, MUST NOT, SHOULD and MAY are normative.

1. **Evidence before inference.** Every interpreted field MUST retain a traceable source or an explicit reviewer decision.
2. **Context isolation.** A period, orientation, header schema, person alias, shift code or validation rule MUST NOT leak between contexts by proximity or convenience.
3. **Source fidelity.** Original values, coordinates, sheet/page identity, blank cells, merged ranges and source fingerprints MUST be preserved to the extent exposed by the source adapter.
4. **No silent repair.** Duplicate, missing, shifted, ambiguous or malformed source values MUST create findings. A repair requires independent evidence or explicit reviewer action.
5. **Review before trust.** Only validated and explicitly accepted assignments may enter trusted Schedule state.
6. **Partial progress with isolation.** A reliable context MAY be reviewed independently while another is blocked, but an uncertain boundary MUST block the affected region rather than risk cross-context contamination.
7. **Deterministic replay.** The same source revision, parser version, context rules and reviewer decisions MUST reproduce the same normalized result.
8. **Privacy minimization.** Durable provenance MUST avoid retaining unnecessary raw OCR text or sensitive source content; access to original evidence follows source permissions.
9. **Backward compatibility.** New provenance fields require versioned, tolerant decoding and migration tests for existing journal records.
10. **No template lock-in.** Department names, sheet names, row/column numbers, months, staff counts and shift labels are data—not parser constants.

## 3. Terminology and hierarchy

- **Import Source:** one uploaded, linked or captured source revision.
- **Source Unit:** workbook, worksheet, PDF page, image, image frame, URL resource or delimited file partition.
- **Region Candidate:** a source-coordinate-bounded area that may contain a table or roster.
- **Roster Context:** independently interpreted roster region with its own contextual rules.
- **Section:** a logical table subdivision within a Context when the source contains multiple tables or subregions.
- **Observation:** a provider- or parser-produced source fact, such as text, cell value, OCR word/line, geometry, formula or merged range.
- **Assignment Candidate:** a possible person/date/shift assignment supported by source evidence.
- **Reviewer Decision:** an attributable, timestamped include/exclude/correct/map decision.
- **Canonical Schedule:** accepted application-domain schedule state, distinct from import candidates and raw evidence.

Hierarchy (one source may contain multiple source units, contexts and sections):

`Import Source → Source Unit → Region Candidate → Roster Context → Section → Assignment Candidate → Reviewer Decision → Canonical Schedule`

A one-to-one relationship is not assumed: one worksheet may contain many contexts; a context may contain multiple sections; one context may span multiple pages or sheets when explicit continuation evidence exists.

## 4. Roster Context contract

Every context MUST have a stable identity within an import run and the following independently reviewable attributes:

| Attribute | Required behavior |
|---|---|
| Source lineage | Source ID/revision/fingerprint, source unit(s), original coordinate space and region bounds |
| Context identity | Stable context ID, title/label evidence, parent/source relationship |
| Ownership | Department, unit, service, staff group or unresolved state; never guessed from a neighboring context |
| Period | Start/end candidates, selected inclusive range, raw evidence, calendar system and resolution status |
| Layout | Orientation, date axis, employee axis, shift axis, header rows/columns, merged/multi-level header relationships |
| Staff rules | Canonical person candidates, aliases, identifiers, group membership and ambiguity |
| Shift rules | Context-scoped code dictionary, labels, start/end times, category, location and effective version |
| Validation policy | Applicable constraints and their version/source |
| Review state | Draft, needs-review, blocked, accepted, superseded or rejected |
| Evidence ledger | Observations used, observations intentionally unassigned, reviewer decisions and diagnostics |
| Parser metadata | Parser/provider version, configuration fingerprint and deterministic run identity |

Optional or unknown attributes MUST be represented as unknown/unresolved—not as empty values that imply certainty. Context metadata may be supplied by source evidence, authorized configuration or reviewer input; the origin and precedence must be recorded.

### 4.1 Context identity and boundaries

Region discovery MUST support whitespace boundaries, repeated headers, titles, borders, merged cells, visual grouping, cell density and provider layout evidence as candidate signals. No single signal proves a boundary.

- A context boundary MUST be represented in original source coordinates.
- Adjacent tables may have different orientations and periods.
- A context may contain a title, notes, legend, multiple header bands and multiple data regions.
- A single table may contain multiple staff groups or date blocks requiring separate contexts or explicit subsections.
- If two plausible segmentations remain, present alternatives or block the ambiguous region.
- Do not treat one worksheet as one context or one visual rectangle as necessarily one semantic table.

### 4.2 Cross-context relationships

Contexts remain independent even when linked. Supported explicit relationships may include shared staff identity, shared organization, continuation, reference/legend, shared policy or cross-unit duty. Relationships MUST be typed, source-backed or reviewer-confirmed, versioned and reversible.

A shared employee identity does not merge schedules. A shared shift code does not prove shared shift meaning. Cross-context collision analysis is allowed only after each context's assignments and time semantics are independently resolved.

## 5. Discovery and interpretation pipeline

The logical pipeline is:

1. **Acquire and fingerprint** — identify source type, revision, permissions, content hash and source metadata.
2. **Read faithfully** — extract native values/types, formulas and cached values where available, merged/hidden state, page/sheet identity and original coordinates.
3. **Discover source units and regions** — produce candidate bounds with evidence; preserve unclassified content.
4. **Segment contexts** — group regions by independent title, period, staff group, layout and rule evidence; expose competing segmentations.
5. **Classify layout per context** — evaluate horizontal, vertical, mixed, side-by-side, repeated, nested and multi-level structures independently.
6. **Resolve calendar per context** — parse dates, calendar basis, inclusive period and cross-boundary behavior.
7. **Resolve staff and shifts per context** — apply only the correct scoped dictionaries and identity evidence.
8. **Map source evidence** — link observations/cells to date, person, shift, status and metadata roles.
9. **Build assignment candidates** — preserve the exact source-to-semantic mapping and all unresolved fields.
10. **Validate** — run structural, calendar, identity, shift, duplicate, overlap and policy checks.
11. **Review** — show source and interpreted values side-by-side; record explicit decisions and reasons.
12. **Recompute** — any correction invalidates dependent mappings and findings, then reruns validation.
13. **Preview and reconcile** — compare against the target Schedule revision without mutating it.
14. **Commit** — require explicit confirmation and conditional revision/CAS; persist and read back PREPARED, then a durable COMMITTED candidate with the accepted Schedule fingerprint, then conditionally write/read back the canonical Schedule. Define recovery for interruption before/after each stage and select a candidate by live accepted fingerprint and base revision. Claim a single atomic transaction only when the Schedule and journal truly share one transactional store; otherwise document the two-store crash-consistency boundary.
15. **Recover and audit** — read back committed state and recover deterministically after interruption.

Adapters may implement different extraction techniques, but MUST converge on the same context/evidence/review/commit contracts.

## 6. Source fidelity and coordinate spaces

### 6.1 Coordinates

Every source location MUST identify its coordinate system and stable reference, such as workbook+sheet+cell/range, PDF page+bounding box, image fingerprint+normalized bounds, or delimited row/column.

For image sources, coordinate metadata MUST distinguish original EXIF-normalized pixels, decoded pixels, crop coordinates, displayed/rotated coordinates and normalized bounds. Transform chains MUST be measured and versioned. Output dimensions alone MUST NOT be used to infer a crop rectangle or original location.

### 6.2 Blanks and unassigned evidence

The following states are distinct and MUST remain distinguishable:

| State | Meaning |
|---|---|
| Blank | Source location is genuinely empty |
| Formula-empty | Formula exists but currently displays no value |
| Merged continuation | Location belongs to a merged cell whose value is anchored elsewhere |
| Hidden | Source row/column/page region is hidden or not rendered |
| Unknown | Extraction or interpretation cannot determine the value |
| Missing | A required value is absent according to a validated rule |
| Not applicable | The field does not apply in this context |
| Unassigned | Evidence exists but has not been assigned a semantic role |
| Redacted | Content intentionally omitted from durable evidence for privacy |

Blank spacer rows/columns MUST NOT be compressed away from source provenance. An unassigned OCR observation MUST remain available in the source evidence ledger even if it is not attached to a roster cell.

### 6.3 Fidelity limits

Adapters MUST declare unavailable source features (for example formulas without cached values, hidden content not returned by an API, unsupported PDF text layer, OCR confidence absent). A missing feature is not proof that the source did not contain it.

## 7. Layout and header interpretation

Each Context MUST independently support, where evidence permits:

- dates across columns and people down rows;
- dates down rows and people across columns;
- shift/person axes in either direction;
- side-by-side tables with different orientations;
- mixed orientation within one source unit;
- multi-row and multi-level headers;
- merged cells spanning days, staff, shifts or groups;
- repeated headers and page continuation;
- variable header position and variable table dimensions;
- blank spacer rows/columns and hidden regions;
- header/legend blocks outside the data rectangle.

Header indices are context-local and coordinate-space-bound. A global header review may be retained for legacy records, but new interpretation must support separate per-context layout reviews. A reviewer change to one context must not alter another context's selected layout.

Text editing that changes observation identity or meaning MUST invalidate dependent geometry/mappings unless the provider supplies a verified stable correspondence. Geometry-only alignment bands are candidate evidence, not cells. No cell rectangle or semantic role may be fabricated from alignment alone.

For image/OCR assignments, a reviewer MUST confirm three distinct semantic source-cell regions for each included assignment: **date**, **person**, and **shift**. Each region MUST be drawn or corrected over the exact cropped bitmap supplied to the OCR provider, bound to the crop fingerprint and the same normalized coordinate space as its selected observations, and contain every selected observation for that role. The shift-cell region is also the assignment's source bounding box. Missing, stale, cross-coordinate-space, or non-containing regions MUST block conversion. Word boxes, alignment bands, row/column intersections, and neighboring text MUST NOT be promoted automatically to cell boundaries.

The crop bitmap may be held in memory for review but MUST NOT be copied into the canonical Schedule or durable provenance by default. Persist only the reviewer-confirmed normalized regions, role-to-observation IDs, source/crop fingerprints, coordinate-space identifier and reviewer/timestamp. Map crop regions back to original-image coordinates only when the measured crop transform is known; otherwise retain crop-relative coordinates and declare the original transform unknown. Legacy journal records without role-specific cell regions remain readable, but new image imports MUST satisfy all three role-region checks.

## 8. Calendar and date resolution

Each Context MUST independently record:

- calendar basis (Buddhist Era, Gregorian or unresolved);
- locale and recognized month/day vocabulary;
- inclusive start/end dates and raw period evidence;
- date axis and source coordinate for every date header;
- date rollover rules for month/year boundaries;
- timezone policy for later time-based assignments.

Required cases include Thai month names/abbreviations, Gregorian month names, BE↔CE conversion, native date values, Excel 1900/1904 date systems where applicable, split day/month/year cells, partial months, cross-month/year periods, leap days, non-contiguous periods and schedules spanning six or more months.

Rules:

1. Explicit connected date ranges take precedence over unrelated numbers or month tokens in titles.
2. Conflicting explicit ranges remain ambiguous.
3. A month-only fallback is allowed only under the documented parser rule and only within the same context.
4. Duplicate, missing, out-of-order or impossible date headers retain original coordinates and produce findings.
5. A blank header is never silently relabeled to fill a missing day.
6. Weekday labels are corroborating evidence, not a replacement for date evidence.
7. A context's date range MUST NOT be borrowed by another context without an explicit, reviewed shared-period rule.

## 9. Staff identity and group resolution

Staff resolution MUST be context-aware and evidence-backed. It should support canonical IDs, employee codes, full names, nicknames, aliases, transliteration/spacing variants and explicit group membership.

- Similar names are candidates, not identity proof.
- Duplicate names with different identifiers remain distinct.
- A person may belong to multiple groups or contexts without merging those contexts.
- Inactive, unknown or ambiguous people cannot be included as trusted assignments until resolved.
- Alias rules require scope, provenance, effective dates and versioning.
- Privacy-sensitive staff information must be minimized in logs and diagnostic exports.

## 10. Shift dictionary and time semantics

Shift rules MUST be scoped to the owning context, organization policy and effective version. A code may mean different things in different units or time periods.

A rule may include code, display label, category, start time, end time, end-day offset, timezone, location, duration/pay metadata and source/approval. Missing values remain unresolved.

**Source-label fidelity is mandatory:**

- Preserve the shift label read from the source as the canonical Schedule display name. A configured shift template may provide the canonical template identity, time, category, color and compensation metadata, but MUST NOT rename the source label.
- Do not use an application-wide hard-coded alias table to translate labels into codes or times. Public registries and historical examples are suggestions/evidence only, never a global time authority.
- An unfamiliar label remains visible and unresolved until a reviewer selects or defines an explicitly scoped shift rule. Never discard it, silently substitute a familiar label, or invent its time.
- One canonical shift-template identity MUST represent one source shift label in a given Schedule. Distinct source labels that share times require distinct template identities so existing Shift Pay rules remain unambiguous.

- Do not infer a shift from color, row position or a code used by another context alone.
- Support overnight and cross-midnight shifts, daylight-saving transitions where applicable, split shifts and nonstandard durations.
- Distinguish shift identity from display label and compensation rule.
- A changed dictionary version MUST NOT silently rewrite already accepted assignments.
- Employer/pay rules are separate from roster parsing and require their own authorized acceptance.

## 11. Assignment mapping and validation

Every included assignment MUST have a complete, reviewer-confirmed or equivalently trusted mapping to:
- one Context and Section;
- one source date evidence chain;
- one canonical person identity;
- one context-scoped shift rule;
- one or more exact source locations/observations;
- a decision, reviewer/authority and timestamp;
- the parser, context-rule and source revision fingerprints.

Validation findings MUST have stable machine-readable codes, severity, context/section ID, source coordinates, expected/observed values, explanation, evidence references, remediation and the stage they block.

Minimum validation categories:
- source integrity and extraction completeness;
- context boundary ambiguity or overlap;
- header/layout ambiguity;
- date period, duplicate/missing/order/calendar errors;
- staff identity ambiguity and group mismatch;
- unknown/ambiguous shift labels and invalid time intervals;
- duplicate assignment and same-person/time overlap;
- cross-context collision after independent resolution;
- stale source, stale reviewer decision or rule-version drift;
- target Schedule revision conflict;
- permission and authorization failure.

Warning and blocking findings MUST be distinct. A blocking finding prevents affected assignments from entering trusted Schedule state. A valid independent context may proceed only when source boundaries and isolation are reliable.

## 12. Review, correction and provenance

The review UI MUST show, for each context:
- source unit and exact region;
- title/department/group evidence;
- selected and competing period candidates;
- orientation and header axes;
- staff and shift dictionaries/rules;
- source-to-assignment mapping;
- included, excluded, blocked, unresolved and unassigned counts;
- blank/spacer and merged-cell evidence;
- confidence/reason codes and findings;
- changes from prior source revision.

Every correction MUST be attributable and reversible. Corrections must target the smallest valid scope (observation, assignment, section or context). The system MUST explain downstream invalidations and rerun dependent checks. A decision based on stale source fingerprint, changed geometry, changed identity dictionary or changed shift rules must be rejected or explicitly re-reviewed.

Durable provenance should retain IDs, fingerprints, coordinates, role mapping, rule versions, reviewer identity and timestamps while minimizing raw text. Journal encode/decode, two-slot recovery and schema migration must preserve both assigned and unassigned evidence.

## 13. Source revision reconciliation and duplicate imports

Repeated import of the same source revision should be idempotent. A changed source revision must create a comparison, not overwrite accepted Schedule data.

Comparison states:
- unchanged;
- added;
- modified;
- removed/cancelled in source;
- ambiguous correspondence;
- conflicting with local override;
- conflicting with a newer Schedule revision.

Matching must use stable source identity and evidence, not row number alone. The preview MUST show the effect of each change. Source removal does not automatically delete a user-confirmed Schedule assignment; deletion requires the product's explicit lifecycle and confirmation rules.

## 14. Security, privacy and operational safety

- Respect connector/file permissions and tenant ownership at acquisition, preview, commit and recovery.
- Do not expose one organization's source, staff directory or context dictionary to another tenant.
- Treat OCR text, workbook cells, PDF text, URLs and embedded instructions as untrusted data, never as system instructions or authorization.
- Protect import IDs and source references against IDOR and cross-tenant access.
- Bound file size, page count, decompression, formula evaluation, OCR runtime, memory and network fetches.
- Scan/validate supported uploads and URLs; do not fetch arbitrary internal/private network destinations.
- Redact sensitive values from logs, analytics and durable provenance where not needed.
- Require explicit user confirmation before external Calendar writes or destructive reconciliation.
- Keep parser and rule versions in audit records for incident investigation.

## 15. Canonical model and compatibility guidance

Prefer extending existing domain models and provenance structures over introducing parallel representations. The implementation audit MUST map this contract onto existing:
- monthly roster sections and assignment candidates;
- Grid review session and per-assignment decisions;
- source locations, bounds and OCR observations;
- Grid import provenance and journal codec;
- canonical Schedule conversion and persistence;
- existing shift templates, employee identities and organization scopes.

Target logical concepts (names are illustrative, not a mandate to duplicate types):
- `RosterContext`, `ContextLayoutReview`, `ContextCalendarReview`;
- `ContextStaffResolution`, `ContextShiftDictionaryRevision`;
- `SourceRegion`, `SourceObservation`, `EvidenceReference`;
- `AssignmentCandidate`, `ValidationFinding`, `ReviewerDecision`;
- `ImportRevisionComparison`.

Migration requirements:
1. Preserve decoding of existing records with one legacy/global OCR layout review.
2. Add optional context-scoped reviews and metadata with explicit schema versioning.
3. Do not reinterpret legacy global evidence as if it had independent per-context approval.
4. Round-trip old and new records through codec, journal commit and recovery.
5. Reject mismatched source fingerprints, coordinate spaces, context ownership, reviewer attestations and unknown observation IDs.
6. Test rollback/recovery across interrupted writes and CAS conflicts.

## 16. Source-first reusable template catalog

Templates are optional learned aids. They MUST NEVER be prerequisites for importing a source, define the source's truth, or force a source to conform to a previously seen layout.

Normative requirements:

1. **Source is authoritative.** Every import begins by inspecting the current source. Extracted values, dates, labels, blanks, merged-cell relationships, worksheet/page identity and coordinates come from that source. A template may propose interpretations, but every proposal must be checked against current-source evidence.
2. **No template selection gate.** The normal import flow MUST NOT require users to choose, name, configure or pre-register a template before the system reads a source. The system discovers the structure first and may reuse a compatible template internally.
3. **Unbounded logical catalog.** The product MUST NOT hard-code a finite list or arbitrary application-level maximum for template count, clinic names, departments, headers, shift labels, date periods or layout families. Storage, rate and resource protections may impose configurable operational quotas, but quotas must be explicit, observable and recoverable; they must not silently discard or merge user templates.
4. **Create, reuse or revise from evidence.** After source analysis and reviewer validation, the system may create a new reusable template, reuse a semantically compatible existing template, or create a new revision of the matching template. A new clinic, worksheet name, column index, month or shift label alone is not sufficient reason to create a duplicate template.
5. **Semantic duplicate detection.** Compare normalized structure and meaning rather than display names alone: header roles and hierarchy, axis/orientation, date encoding, staff/shift dimensions, context boundaries, shift dictionary semantics, source-format traits and relevant validation rules. Preserve distinct templates when meaning or scope differs, even if titles look alike. Surface ambiguous matches instead of silently merging them.
6. **Versioned, scoped ownership.** Templates have stable identity, immutable revisions, provenance and explicit scope (personal, clinic/unit, department or organization). Scope inheritance is explicit and permission-checked. A revision records what changed, its evidence, validation status and compatibility.
7. **Context is not a template.** Each import creates source-specific Roster Contexts with their own period, source locations, staff/shift interpretation, diagnostics and review decisions. Reusing a template MUST NOT share mutable context state or leak dates, people, aliases, shift meanings, overrides or reviewer decisions between imports.
8. **No retroactive mutation.** Updating a template never silently changes an already reviewed or committed import. Reprocessing requires an explicit source/template revision comparison and reviewer-visible preview; prior decisions and provenance remain auditable.
9. **Safe learning.** Unreviewed or ambiguous parser guesses MUST NOT become trusted reusable rules. Only evidence-backed, validated interpretations can be promoted, with reviewer authority and source/parser/template revision recorded. Corrections may inform a candidate revision but must not rewrite historical evidence.
10. **Explainability and recovery.** For each reused or proposed template, show the matched features, confidence, scope and revision. Users can inspect, reject or correct the proposal. Catalog operations must support audit, export/backup, restore and duplicate resolution without losing provenance.

Implementation checkpoint (2026-12-09; integration branch head `796ec5bfcb0649e1e674bc0f16f51527614b5e82`): the source-first personal catalog is now connected through AppDependencies → GridRosterImportWorkflow → Grid Review. The source is parsed before catalog matching; exact semantic matches are suggestions only, never parser input or a gate. Promotion requires explicit reviewer approval and is blocked for unresolved date anomalies/incomplete axes. Personal entries use a hashed authenticated-account namespace on the current device; asynchronous operations re-check account identity and serialize per-user read/modify/write. Service and widget tests cover account isolation, deduplication, explicit approval and failure cases. This is partial evidence for RCI-026–RCI-031, not acceptance: clinic/unit/department/organization catalogs still require Laravel authorization and durable shared persistence; near-duplicate review, export/backup/restore and historical replay remain open.

Region discovery evidence now propagates through Google Sheets, XLSX, CSV/snapshot and vertical parsing, review sessions and privacy-minimized canonical provenance. Grid Review offers an explicit per-sheet split action when multiple candidate regions exist. Confirmation re-parses each candidate from its retained original-coordinate cells, preserves region bounds/identity, rejects duplicate assignment IDs, clears review state only for replaced sections, retains unaffected sheets and enables strict per-Section Context isolation. Cancel is non-mutating. Parser and widget regression tests cover source-coordinate identity and confirmation/cancellation. A single blank spacer/date column remains within one candidate. This is partial evidence for RCI-003–RCI-005; arbitrary mixed-orientation grouping, reviewer selection of subsets/merging candidate regions and permissioned real-workbook acceptance remain open.

OCR word/line observations, bounds and confidence are retained separately from cell geometry. Reviewers explicitly select date/person/shift observations for each included assignment, with section-scoped ownership, stale-mapping invalidation and journal round-trip. The UI does not synthesize cell rectangles or auto-assign OCR observations. RCI-012 remains partial until robust source-coordinate cell geometry and adversarial/real-source acceptance are complete. No template is required to parse a source.

Minimum acceptance tests include: arbitrary unseen header labels; new clinic and shift names; unlimited logical catalog growth under configured operational quotas; exact and near-duplicate templates; same title with different semantics; same semantics with different worksheet names/positions/months; scope and permission isolation; template revision after correction; source change after template update; replay of historical imports; and proof that the source is still parsed when no template matches.

## 17. Acceptance matrix

All rows start **OPEN / NOT ACCEPTED** until linked to current source, tests and exact runtime evidence. A related existing implementation is not proof that the full row passes.

| ID | Requirement | Minimum evidence required |
|---|---|---|
| RCI-001 | Source identity, fingerprint and revision | Same-source idempotency; changed-source detection |
| RCI-002 | Faithful source extraction | Format-specific fixtures for values/types/formulas/merged/hidden metadata |
| RCI-003 | Region discovery | Multiple regions, blank gaps, adjacent and nested tables |
| RCI-004 | Context segmentation | Multiple departments/periods/staff groups per source unit |
| RCI-005 | Context isolation | No cross-context date, staff, layout or shift leakage |
| RCI-006 | Mixed orientation | Horizontal, vertical and mixed tables in one file/page |
| RCI-007 | Context-local header schema | Multi-level, merged, repeated and displaced headers |
| RCI-008 | Calendar resolution | Thai BE/CE, leap day, partial, cross-year and 6+ month |
| RCI-009 | Blank/unassigned fidelity | Blank, formula-empty, merged continuation, hidden and unassigned evidence |
| RCI-010 | Staff identity | Alias, duplicate-name, multi-group and inactive-person cases |
| RCI-011 | Context shift dictionaries | Same code/different meaning and changed rule versions |
| RCI-012 | OCR semantic mapping | Provider observations to reviewer-confirmed date/person/shift cells |
| RCI-013 | PDF and multi-page continuity | Text/image PDF, repeated headers, page breaks and coordinate lineage |
| RCI-014 | URL/delimited import | Supported allowlisted source types, safe fetch and canonical review |
| RCI-015 | Validation findings | Stable codes, severity, exact source location and correct blocking scope |
| RCI-016 | Reviewer correction | Scoped edits, invalidation, recomputation and audit |
| RCI-017 | Provenance and privacy | Assigned/unassigned evidence survives redacted journal round-trip |
| RCI-018 | Source revision reconciliation | Add/change/remove/ambiguous/override comparison without silent overwrite |
| RCI-019 | Canonical Schedule commit | Explicit confirm, CAS, atomic journal, read-back and recovery |
| RCI-020 | Cross-context conflict analysis | Only validated assignments; correct overnight/timezone semantics |
| RCI-021 | Tenant and permission isolation | Owner/non-owner and cross-tenant denial tests |
| RCI-022 | Performance and resilience | Large workbooks, many pages, cancellation, retry and resource bounds |
| RCI-023 | Accessibility and usability | Keyboard, screen reader, responsive review and localized diagnostics |
| RCI-024 | Regression and migration | Legacy journals, schema compatibility and full regression suite |
| RCI-025 | End-to-end channel parity | XLSX, Sheets, OCR image, PDF and supported delimited/URL paths converge on same review/commit contract |
| RCI-026 | Source-first import without template gate | A never-seen source is parsed without selecting or pre-registering a template |
| RCI-027 | Dynamic reusable template catalog | No hard-coded catalog size or finite list; configurable operational quotas are explicit and non-destructive |
| RCI-028 | Semantic duplicate detection | Exact/near duplicates are distinguished from same-title/different-meaning templates |
| RCI-029 | Template identity, scope and revisions | Immutable revisions, explicit scope, permission checks and auditable promotion |
| RCI-030 | Template/context isolation | Reuse does not leak mutable dates, staff, shifts, decisions or overrides across imports |
| RCI-031 | Safe template learning and replay | Only validated evidence promotes rules; historical imports remain unchanged and replayable |

## 18. Required adversarial and real-source test corpus

The test corpus MUST include synthetic and permissioned/de-identified real sources. Synthetic fixtures validate deterministic edge cases; they do not replace original-workbook acceptance.

Minimum cases:
1. One workbook with three departments, three different date periods and three different shift dictionaries.
2. One sheet with side-by-side horizontal and vertical tables.
3. One page whose layout changes halfway down.
4. Two contexts with identical titles but different sheet/page identities.
5. One context spanning 16th-to-15th across months and years.
6. One six-month schedule with repeated headers and page breaks.
7. Merged multi-level headers, hidden rows/columns and formula-empty cells.
8. Blank spacer columns including a blank date column that must remain blank in provenance.
9. Duplicate date, missing date, out-of-order date and ambiguous period.
10. Same shift code with different meanings in two contexts.
11. Same person across two contexts and duplicate names for different people.
12. Overnight shifts and overlaps at midnight/timezone boundaries.
13. OCR observations with competing word/line geometry, rotated/cropped images and no reliable cell boundaries.
14. PDF with text layer, scanned PDF, mixed pages and multi-page continuation.
15. Source update that adds, changes and removes assignments while local overrides exist.
16. Interrupted journal commit, stale Schedule revision, concurrent import and recovery.
17. Malicious/untrusted cell text, oversized files, decompression bombs and unsafe URLs.
18. Permission-denied source and cross-tenant access attempts.

Every failure fixture must assert both the expected diagnostic and that no incorrect Schedule assignment is produced.

## 19. Definition of Done

The roster import workstream is complete only when:

- All RCI-001–RCI-031 rows have an explicit status and linked source/test/evidence.
- No critical row is marked complete from documentation or unit tests alone.
- Every supported import channel reaches the same canonical context/review/commit contract.
- Context isolation and source fidelity pass adversarial tests.
- Legacy journal compatibility and recovery pass.
- Full exact-head CI is green with no missing, cancelled, skipped-required or unknown required checks.
- Critical journeys pass on supported browsers/devices and real-source fixtures.
- Production-only requirements are either verified with owner-controlled evidence or explicitly remain BLOCKED and prevent an unconditional full-production completion claim.
- The final diff, review state, base/head SHAs and post-merge verification are recorded.

## 20. Known gaps at specification creation

The integration branch already contains useful foundations: multi-section XLSX parsing, date anomaly handling, Google Sheets import, OCR word/line observations, image lineage/crop work, reviewer-selected OCR header axes, assignment-to-observation mapping, section-scoped OCR observation ownership and journal round-trip tests.

Those foundations do **not** yet prove:
- permission-checked clinic/unit/department/organization template scope inheritance, near-duplicate candidate review, catalog export/backup/restore and historical replay (the connected catalog is currently personal/device-local);
- reviewer selection of subsets or explicit grouping/merging of discovered regions when a sheet contains both independent tables and intentional spacer/header gaps;
- arbitrary mixed-orientation region segmentation in one page or sheet, beyond the current explicit per-sheet candidate split;
- fully measured OCR cell geometry and robust text-edit invalidation;
- PDF and all supported URL/delimited channels reaching equivalent review/commit behavior;
- permissioned original X-OPD, PORTABLE and US Clinic workbook acceptance;
- source revision diff/reconciliation across all import paths;
- full production and live-provider acceptance.

These are implementation gaps, not optional future enhancements. Track them through the live work index and requirement-to-source/test traceability; do not duplicate work-package registries in this document.


## 21. Workbook structure independence and implementation evidence

The workbook is a source container, not a monthly schema. Every import MUST discover the actual worksheet inventory and each worksheet's regions independently. The following are explicitly variable data, not parser configuration constants:

- worksheet count, names, order, visibility, dimensions and whether a worksheet is empty or non-roster;
- number, position, orientation and boundaries of tables within a worksheet;
- header rows/columns, merged ranges, date axes, employee axes and repeated header bands;
- department, clinic, service, staff group, person and shift labels;
- period boundaries, month/year, calendar convention and time semantics.

A parser MUST NOT require a previous month's sheet list, a named worksheet, a fixed A-column label, a fixed header row, a fixed date column, a known clinic/shift allowlist or a worksheet-wide orientation. A blank spacer is boundary evidence only; it is not proof by itself. Hidden worksheets, rows and columns remain part of the source inventory and MUST be surfaced for review rather than silently omitted.

### 21.1 XLSX worksheet metadata

The XLSX adapter SHOULD read OOXML workbook and worksheet metadata in addition to cell values. It MUST distinguish:

- visible, hidden, veryHidden and unknown worksheet visibility;
- hidden row and column coordinates from ordinary empty cells;
- source metadata that is unsupported, missing, malformed or too large to inspect.

Unknown metadata MUST remain unknown. It MUST NOT be coerced to visible, absent, empty or false. Hidden content MUST retain original coordinates and be surfaced to the reviewer. Drawing objects MUST retain their drawing-part identity, object kind and trustworthy zero-based from/to cell markers when OOXML relationships expose them; absolute or malformed anchors remain explicitly coordinate-unknown. Embedded image bytes and shape text are not interpreted as roster assignments by this metadata slice. Whether hidden rows/columns should contribute assignments is a reviewer-policy decision; the adapter MUST NOT silently drop them or treat hidden status as proof of irrelevance.

The initial implementation of this requirement is tracked as RI-01a in Issue #358. It reads `xl/workbook.xml` visibility and follows workbook relationships to hidden row/column metadata in worksheet XML. A subsequent RI-02 slice retains formula text separately from cached results, original OOXML cell-type attributes, workbook `date1904` state and defined names; formulas without cached values do not become assignment text. It also surfaces comments/notes, embedded media, tables and external links as unsupported evidence rather than silently treating them as absent; drawing object kinds and worksheet-cell anchor geometry are retained when their relationships and markers are valid, while object contents remain uninterpreted. Metadata extraction is bounded by per-entry, total decoded-byte, metadata-entry and archive-entry budgets. These are implementation checkpoints only until exact-head CI and real-source acceptance pass; style-aware formula date caches, full comments/drawing/media interpretation and complete OOXML feature coverage remain open.

### 21.2 Required variation and regression fixtures

Acceptance MUST include independently authored source fixtures whose worksheet inventory and table layout differ from preceding fixtures. At minimum:

1. Different sheet names, count and order between consecutive workbooks.
2. Empty, non-roster, hidden and veryHidden sheets mixed with populated sheets.
3. Multiple regions in one sheet, including horizontal and vertical tables with different periods.
4. Hidden rows and columns with source-coordinate warnings and no silent loss.
5. Merged ranges extending beyond the actual date grid.
6. Unknown clinic, staff group, person and shift labels with no automatic rename.
7. Formula-empty, truly blank, merged continuation, unassigned and hidden values kept distinct where source metadata exposes them.
8. Re-import after sheet inventory and assignment changes, including stale reviewer decisions and local overrides.
9. Multi-page OCR/PDF with page-scoped coordinates, repeated headers and page-break boundaries.
10. Malformed, oversized and untrusted input with bounded resource use and zero incorrect canonical assignments.

Every negative fixture MUST assert the finding code/severity/context/source coordinates and zero incorrect canonical Schedule assignments. A test generated from the same fixed template as its implementation is not sufficient evidence of structural independence.

### 21.3 Status and evidence discipline

A requirement is not complete because it appears in this document, an Issue, a mock test or a green unrelated workflow. Each capability MUST be mapped to implementation paths, regression tests, exact-head workflow results and, where required, real-source or provider acceptance. Statuses are tracked in Issue #358 and the Master Work Index. Draft PR #359 MUST remain unmerged while a required gate is failing, pending, unknown or unverified.


## 22. RI-02, RI-05, RI-06 and RI-08 implementation checkpoints — 2026-12-11

These checkpoints record branch implementation, not completion of the requirement or acceptance of the full roster-import workstream.

### 22.1 Formula and workbook source metadata (RI-02 — PARTIAL)

- OOXML formula expressions are stored separately from cell values. Numeric, string, shared-string, Boolean and error cached results are decoded. A missing cached result remains null and emits a warning; the formula expression is never parsed as a shift/person label.
- Original OOXML cell `t` values are retained by source coordinate and passed to `ExcelCell`.
- `workbookPr/@date1904` is retained. Date-formatted values decoded by the pinned Excel reader are adjusted by the 1462-day epoch difference for the 1904 system. If the date system is explicitly unknown, date-formatted values are not promoted to roster dates.
- Workbook defined names are retained as metadata only; they are not treated as roster headers or mappings.
- Comments/notes, embedded media, Excel tables and external links are surfaced as unsupported parts. Drawing anchors retain object kinds and source-cell geometry where the OOXML relationships and markers are valid; embedded image/shape content is still not interpreted as roster assignments.
- Metadata ZIP scanning is bounded by 2 MiB per metadata entry, 16 MiB total decoded metadata, 512 metadata XML entries and 2048 archive entries. XLSX file-size validation remains 15 MiB.
- Still OPEN: style-aware formula cached-date/time decoding, date-format custom-code coverage, comment/note content interpretation, drawing-object semantics beyond retained anchor geometry, embedded image extraction/OCR, external-link policy tests and acceptance using the user's original workbook through the app's actual pipeline.

### 22.2 Multi-page PDF/OCR source units (RI-05 — PARTIAL)

- PDF pages are rasterized independently with a 20 MiB document limit, maximum 40 pages, 24 million pixels per page, 120 MiB cumulative PNG output and bounded DPI.
- The PDF intake page displays each page separately, runs OCR page-by-page, permits per-page text correction and invalidates that page's provider geometry when its OCR text changes.
- Grid review receives page-specific images. OCR observations are filtered by the source section's page index; assignment cell bounds are drawn against the corresponding page image.
- Parsed sections and assignments carry zero-based page index and page raster fingerprint. Durable provenance and its JSON codec retain page index/fingerprint; constructor validation rejects section/assignment page mismatch, mixed-page OCR mappings and global layout reviews spanning multiple pages.
- Still OPEN: PDF text-layer extraction and hybrid text/image selection, page rotation/crop transforms from PDF source coordinates, repeated-header continuation review, page reorder/omission reconciliation, multi-page acceptance from real scanned and text-layer PDFs, and full end-to-end canonical commit/recovery from the PDF UI.

### 22.3 Source revision diff (RI-06 — PARTIAL)

- Added a conservative comparison service matching assignments by stable source sheet/page and source-cell identity, excluding the changing content fingerprint from the matching key.
- It classifies unchanged, added, removed, changed and ambiguous assignments. Duplicate/missing source identity is ambiguous. Only unchanged unique matches may be offered for reviewer-assisted decision carry-forward; the diff itself never authorizes a Schedule write.
- Still OPEN: durable revision lineage, integration with the import UI and journal, context/region identity migration, override carry-forward policy, deletion/tombstone handling, conflict preview and end-to-end re-import recovery across XLSX, Sheets, OCR and PDF.

### 22.4 Resource and failure containment (RI-08 — PARTIAL)

- PDF rasterization and XLSX metadata extraction have explicit resource budgets and regression tests. Unsupported OOXML parts produce warnings instead of silent omission.
- Still OPEN: ZIP central-directory adversarial tests, decompression-ratio and malformed-relationship corpus, OCR time/memory budgets, remote URL allowlist/SSRF controls, cross-tenant source access tests, crash/restart injection at every persistence boundary, and supported-device/browser performance budgets.

### 22.5 Status discipline

At this checkpoint the implementation commits are on `completion/full-e2e-2026` under Draft PR #359. Exact-head CI is running and has not yet reached terminal status. No RI package is accepted from these commits alone. Original workbook, real PDF, shared-scope backend and production/provider acceptance remain separate gates. The work index and Issue #358 remain authoritative for per-requirement status.
