# RI-03 — Context Semantics

## Purpose and boundary
Resolve dates, people, departments, shift labels and region ownership without allowing evidence from one table, department, sheet, page or schedule period to leak into another. RI-03 consumes RI-02 source evidence and produces context-bound candidates; it must not guess missing facts.

## Context model
Each candidate and each source observation must carry an explicit context envelope:
- source fingerprint and revision;
- sheet/page and original source coordinates;
- region/section identifier and parent/child region relation; the persisted `sourceRegionIdentity` must exactly match the owning section's source spreadsheet, sheet, page fingerprint, region ID and source bounds, and provenance rejects a context copied from a neighboring region;
- department/unit/team context and its evidence source;
- schedule period, date axis, calendar system and locale;
- employee/person label plus identity-resolution state;
- raw shift label, normalized label, configured rule/template ID and rule version;
- parser/analyzer version and confidence/ambiguity diagnostics.

Context inheritance is explicit and bounded. A date header may apply to cells in its own region according to a documented layout rule; it must not leak across a separator, unrelated table, department boundary, sheet or page. A person heading and a shift legend must have separately traceable scopes.

## Required behavior
1. Separate observed source text from normalized semantics and canonical values.
2. Resolve Buddhist/Gregorian year and date order only from explicit source/context evidence; retain the original token and the applied interpretation.
3. Scope employee names/IDs, department headings, date axes, shift legends and templates to the smallest supported region.
4. Prevent proximity-only matching across region boundaries. A nearby date/person/shift label is not sufficient unless a supported structural relation connects them.
5. Preserve unknown, conflicting and duplicate evidence. Do not silently choose the first match.
6. Treat user-confirmed mappings and templates as authoritative, versioned configuration. New source content may propose a change but cannot overwrite a confirmed rule.
7. Keep ambiguous, unsupported and unresolved candidates out of Schedule/Calendar sync until a reviewer explicitly resolves them.

## Acceptance criteria
- **AC-03.1 Context completeness:** every candidate has a source locator and region/context identifier, or is explicitly marked unresolved.
- **AC-03.2 Scoped inheritance:** date/person/department/shift context only propagates through validated structural relations inside its declared scope.
- **AC-03.3 Cross-region isolation:** identical labels and nearby cells in adjacent departments, sheets, pages or tables cannot be paired without a verified relation.
- **AC-03.3a Persisted context binding:** a section context snapshot cannot be reused by another region on the same worksheet; exact source-region identity is checked when provenance is constructed and recovered.
- **AC-03.4 Date semantics:** Buddhist/Gregorian, partial-year, cross-year, locale and date-order interpretation retain raw token, evidence and selected calendar.
- **AC-03.5 Person semantics:** display labels, employee identity, aliases and duplicate names remain distinct; unresolved identity is never auto-merged.
- **AC-03.6 Shift semantics:** raw label, normalized label and configured shift rule are separately stored; unsupported shifts are retained as unconvertible rather than dropped.
- **AC-03.7 Configuration precedence:** confirmed personal/shared rules remain unchanged across imports, sessions, devices and app upgrades unless an authorized versioned change is approved.
- **AC-03.8 No silent conversion:** all readable entries are classified as converted, ambiguous, unsupported or unresolved; no item disappears from accounting.

## Test matrix
| Area | Scenario | Required assertion |
|---|---|---|
| Region boundaries | adjacent departments/tables with same labels | no cross-region date/person/shift association |
| Header hierarchy | merged and multi-level headers | context follows only explicit parent-child structure |
| Date axis | Thai Buddhist, Gregorian, partial year, cross-year | raw token and interpretation evidence retained |
| Personnel | duplicate names, aliases, missing IDs, staff groups | no identity collapse without evidence |
| Shift labels | same code with different department legends | rule resolution remains region-scoped |
| Ambiguity | conflicting date/person/shift candidates | retained with reasons; not sync eligible |
| User rules | changed source label after confirmed mapping | suggestion/conflict only; no silent mutation |
| Regression | multi-sheet, mixed horizontal/vertical source | deterministic context ownership and replay |

## Dependencies
- RI-02 source fidelity, original coordinates, merged/header/drawing metadata.
- RI-04 review decisions for ambiguity and context correction.
- RI-07/CFG versioned catalog, rule ownership and audit trail.
- SCH canonical Schedule contract and explicit approval boundary.

## Evidence and exit gate
Every test report must include source fingerprint, region IDs, context graph, candidate classification and expected/actual associations. Acceptance requires negative tests proving that plausible but unrelated neighboring evidence is rejected, plus positive source-derived fixtures and durable provenance read-back.
