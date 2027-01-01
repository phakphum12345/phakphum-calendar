# UX/UI audit — 2026-12-31

## Scope and evidence

- Repository: `phakphum12345/phakphum-calendar`; branch: `main`; audited baseline: `7bdceedf12562d52a85dc5d28e4606f7452e0b90` (reconciled 2027-01-01).
- This is a source-level audit of navigation and key Flutter presentation entry points. It is not a screenshot review, installed-app test, accessibility certification, or production acceptance.
- The audit reuses existing feature pages and widgets. It does not propose rebuilding existing calendar, import, Shift Exchange, Shift Pay, or Google Sync capabilities.

## Main-source reconciliation — 2027-01-01

- Reconciled the prior audit baseline `0d12cc57fe16fca6489b0c82d59b23e92122b19a` against current `main` at `7bdceedf12562d52a85dc5d28e4606f7452e0b90` using the Git commit comparison.
- The comparison contains 18 commits and 9 changed paths. The only Flutter product-source path in that range is `lib/features/shift_parser/application/monthly_roster_section_parser.dart`; no app-shell/navigation or listed presentation-page/widget path changed in that range. The remaining changed paths are manifests and documentation/status files, including this audit's addition.
- This supports carrying forward the listed presentation-source inventory as a source-level snapshot, but it does not prove the UI was executed, rendered or accepted on a device. The parser change is outside the UI inventory and must be reviewed in the import workstream rather than silently treated as a UI fix.
- The audit remains a source-level review. Runtime screenshots, real viewport/keyboard/screen-reader checks, installed-app flows and production service acceptance are still outstanding under #419/#426 and their related workstreams.

## Verified UI inventory

| Area | Existing source evidence | Audit status |
|---|---|---|
| App shell/navigation | `lib/ui/app_shell.dart`, `app_shell_navigation.dart`, `app_shell_navigation_view.dart` | Responsive horizontal/vertical navigation, reorder/resize/collapse and persisted preferences exist. |
| Monthly roster | `lib/features/schedule/presentation/pages/monthly_schedule_page.dart` | Existing month grid, empty/filter states and day-detail navigation. |
| Import | `lib/features/excel_import/presentation/pages/import_excel_page.dart` | Existing Excel/Google Sheets flow, plus separate PDF and cropped-image import pages and Grid review workflow. |
| Shift Exchange | `lib/features/shift_exchange/presentation/pages/shift_exchange_page.dart` | Existing transaction page and history integration in AppShell. |
| Shift Pay | `lib/features/shift_pay/presentation/widgets/shift_pay_employment_profile_card.dart`, `shift_pay_monthly_statement_card.dart` and related cards | Existing profile, rules, work confirmation, calculation history, personal estimate and statements are composed in the shell's settings/workspace content. |
| Google Calendar | `lib/features/calendar_sync/presentation/screens/controlled_calendar_sync_screen.dart` | Existing preview/result/progress/error presentation and controller actions. |

## Initial UX/UI findings

1. **Feature discoverability and information architecture:** Shift Pay and Google account sync are composed as cards in the settings/workspace content rather than represented as their own `AppShellDestination`. Validate with real user journeys whether this placement is discoverable; do not add duplicate destinations before checking existing settings navigation and user roles.
2. **Import journey is distributed across multiple entry points:** Excel, PDF, cropped image and Grid review are separate pages/workflows. Audit whether users can understand the supported source types and move consistently through Select → Analyze → Review → Resolve → Confirm → Read-back.
3. **Responsive navigation already has substantial behavior:** horizontal tabs and vertical rail, user reorder/resize/collapse and persisted preferences exist. Test the real breakpoints and touch/keyboard interaction before changing layout.
4. **Evidence boundaries must remain visible:** Import and Calendar Sync must distinguish preview from committed changes, partial failures, source evidence, and verified read-back. Existing controllers expose progress/error/result fields; validate the complete journey, not just static widgets.
5. **Accessibility/localization are acceptance items:** inspect semantic labels, keyboard traversal, contrast, Thai/English copy, narrow mobile widths, large text and screen-reader behavior against Issue #419/#426.

## Phase 1 follow-up sequence

- Map all destinations and settings sections to user tasks, role visibility and entry points.
- Trace Import from signed-out and signed-in routes through review, explicit confirmation, persistence and second-import read-back.
- Trace Shift Pay personal and manager flows, including unconfigured backend, unauthorized access, empty state, loading, error, statement issuance and correction.
- Trace Google Sync preview → explicit sync → per-event outcome → provider read-back.
- Run existing widget/integration tests and add only focused missing regression coverage.
- Capture screenshots from a running app on supported viewport sizes before proposing visual redesign.
- Split implementation into small PRs with exact-head CI and post-merge verification. Keep live-provider and production acceptance distinct from tests.

## Related open acceptance issues

- #419 — review UX, confirmation, accessibility and responsive behavior.
- #424 — shift lifecycle, work evidence and compensation statements.
- #423 — Google Calendar OAuth and reliable synchronization.
- #426 — real notifications, AI runtime and accessible bilingual UI.
- #358 — master E2E completion tracker.

## Explicit non-claims

No claim is made that this audit proves installed-app behavior, live Google OAuth, production API readiness, actual device accessibility, or production release acceptance. No source-code behavior was changed by this audit document.


## Existing automated UI-test evidence inspected

| Test file | Coverage observed | Remaining boundary |
|---|---|---|
| `test/app_shell_navigation_test.dart` | Personal/organization destination lists, primary/secondary index mapping and invalid tabs. | Does not prove discoverability with actual content, permissions or real viewport breakpoints. |
| `test/app_shell_navigation_view_test.dart` | Horizontal tab selection and vertical rail rendering. | Does not exercise drag reorder/resize persistence, narrow-width overflow, keyboard traversal or screen-reader semantics end-to-end. |
| `test/import_excel_page_test.dart` | Workbook selection, worksheet selection, preview, column mapping, summary, explicit confirmation and repository persistence. | Does not alone prove the production signed-out route, every source format, second-import durability and full journal read-back. |
| `test/pdf_roster_import_page_test.dart` | Input size guard, cancellation, page-scoped text-layer extraction and OCR fallback. | Real representative PDFs and installed-platform geometry acceptance remain separate. |
| `test/features/shift_pay_employment_profile_card_test.dart` | Unconfigured backend state, server-owned profile history and manager-scoped flows. | Production role/tenant enforcement and real backend operation remain separate. |
| `test/features/shift_pay_monthly_statement_card_test.dart` | Unconfigured state and manager statement issuance/read-back/correction paths. | Real payroll evidence, authorization and production statement acceptance remain separate. |
| `test/v2/calendar_sync_screen_test.dart` | Account/calendar/month summary, disabled actions, progress and surfaced sync errors. | Provider-side read-back and live OAuth acceptance must be proven by integration/live-provider evidence. |

These tests are evidence that relevant UI workflows already exist. Their presence is not a claim that every parent acceptance criterion is complete.
