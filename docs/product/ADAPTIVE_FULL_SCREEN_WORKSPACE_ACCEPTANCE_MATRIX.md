# Adaptive Full-Screen Workspace — Acceptance Matrix

> Status: planned acceptance criteria. Mark PASS only after execution against the exact candidate revision with evidence recorded.

## 1. Page coverage inventory
The source audit must enumerate all actual routes/pages. At minimum inspect:
- Monthly roster and roster detail/editing
- Import hub and every supported import path
- Calendar and sync preview/history
- Search, comparison and validation
- Shift transactions (give, receive, exchange)
- Shift pay, statements and reports
- People, departments, locations and organization administration
- Settings, templates and integrations
- Documentation library/editor/preview
- Authentication, onboarding, help and loading/empty/error states

This list is not assumed exhaustive. Add every discovered route with source path, owner widget, shell, scroll behavior and migration status.

## 2. Responsive viewport matrix

| Profile | Example viewport | Required checks |
|---|---:|---|
| Narrow phone portrait | 320–390 px wide | No clipped primary actions; navigation drawer/compact; readable filters; intentional grid horizontal scroll |
| Phone landscape | 640–900 px wide, short height | Toolbar wraps/collapses; active task is not hidden by vertical overflow |
| Tablet portrait | 768–1024 px wide | Navigation/inspector adapt; main surface remains dominant |
| Tablet landscape | 1024–1366 px wide | Multi-pane layout where useful; sticky/frozen grid behavior |
| Desktop browser | 1280×720 and 1920×1080 | Workspace fills available area; no arbitrary blank space; panels resize |
| Resized desktop | Narrow and short window | No overflow exceptions; controls remain reachable |
| Large text scale | Platform accessibility scaling | Essential labels/actions remain visible and operable |

Record device, OS, browser, viewport, scale factor and screenshot.

## 3. Navigation and tabs
- [ ] Expanded navigation displays destinations and current-page state.
- [ ] Collapsed navigation retains page identity and a discoverable expand action.
- [ ] Tabs scroll horizontally without destructive label shrink.
- [ ] Active tab remains visible/reachable after scroll and resize.
- [ ] Collapse does not close tabs, reset page state or discard drafts.
- [ ] Closing a dirty tab prompts or preserves a recoverable draft.
- [ ] Keyboard order and screen-reader selected/expanded semantics are correct.

## 4. Workspace and layout
- [ ] Main work surface receives remaining viewport after safe areas and required chrome.
- [ ] No arbitrary fixed-height panel unnecessarily constrains the primary task.
- [ ] Focus mode has an obvious exit and restores prior layout.
- [ ] Secondary toolbars collapse/reopen without losing values.
- [ ] Important actions remain reachable on narrow screens.
- [ ] No unintentional nested-scroll trap exists.
- [ ] Orientation/browser/window resize preserves task and unsaved state.
- [ ] Loading, empty, offline, permission and error states fit the shell.

## 5. Roster grid
- [ ] Date/header rows remain visible during vertical scroll where supported.
- [ ] Staff/name column remains visible during horizontal scroll where supported.
- [ ] Horizontal and vertical scrolling do not fight each other.
- [ ] Density and zoom presets change presentation only.
- [ ] Row/column resizing obeys bounds and has reset/non-drag alternatives.
- [ ] Long names, locations and shift labels remain inspectable.
- [ ] Selection, editing, validation and keyboard navigation remain correct.
- [ ] Large-roster performance is measured on a documented representative dataset.
- [ ] Export/print is unchanged by screen-only zoom/density unless specified.

## 6. Import and data integrity
- [ ] Every supported import source remains reachable on supported platforms.
- [ ] Unsupported platform actions are clearly explained and alternatives remain discoverable.
- [ ] Source → extraction/recognition → mapping → diagnostics → preview → explicit confirm → save is preserved.
- [ ] Clipboard image recognition does not embed the source image as roster content.
- [ ] Provenance/source coordinates and warnings remain available through review.
- [ ] Duplicate/missing/out-of-order date diagnostics are not hidden by compact mode.
- [ ] Layout, zoom, filters and orientation do not change parsed values or bypass confirmation.
- [ ] Cancel/back does not save an unapproved draft as roster data.

## 7. Business and integration regression
- [ ] Give/receive/exchange behavior and audit trail are unchanged.
- [ ] Shift-pay calculations and evidence gating are unchanged.
- [ ] Organization membership, roles and authorization are unchanged.
- [ ] Calendar preview, explicit confirmation, idempotency and per-event read-back are unchanged.
- [ ] Layout preferences cannot grant permissions or trigger server mutations.
- [ ] Existing offline/local-only and backend-connected modes remain accurately represented.

## 8. Accessibility
- [ ] Primary controls work by keyboard and touch.
- [ ] Focus is visible and not obscured by sticky panels.
- [ ] Screen reader announces labels, selected/expanded state and validation feedback.
- [ ] Contrast and text scaling are acceptable.
- [ ] Drag interactions have keyboard/tap alternatives.
- [ ] Reduced-motion preference is respected.

## 9. Quality gates and evidence
For each candidate PR attach:
- [ ] Route/page inventory with implementation status.
- [ ] Before/after screenshots for representative phone, tablet and desktop sizes.
- [ ] Automated widget/layout tests for shell, navigation, overflow and state preservation.
- [ ] Existing unit/integration tests for roster, import, transactions, pay and sync.
- [ ] Static analysis, formatting and relevant platform builds.
- [ ] Exact commit SHA and exact workflow run/job results.
- [ ] Manual test notes including failures and known limitations.

A cancelled, skipped, queued, missing or unknown required check is not PASS. Do not merge until all required checks for the exact head revision succeed and review requirements are satisfied.

## 10. Traceability template

| Requirement ID | Requirement | Source/widget | Automated test | Manual evidence | Status |
|---|---|---|---|---|---|
| WSP-NAV-01 | Collapsible navigation preserves active page | To identify in source audit | To add | Screenshot + interaction notes | NOT STARTED |
| WSP-TAB-01 | Tabs scroll without destructive label shrink | To identify in source audit | To add | Narrow viewport run | NOT STARTED |
| WSP-GRID-01 | Grid expands and scrolls predictably | To identify in source audit | To add | Large roster run | NOT STARTED |
| WSP-STATE-01 | Layout changes preserve unsaved business state | To identify in source audit | To add | Orientation/resize run | NOT STARTED |
| WSP-REG-01 | Roster and sync behavior is unchanged | Existing domain services | Existing + regression tests | End-to-end evidence | NOT STARTED |

Replace placeholders with exact source paths and test names during implementation. Documentation review alone cannot mark a requirement PASS.
