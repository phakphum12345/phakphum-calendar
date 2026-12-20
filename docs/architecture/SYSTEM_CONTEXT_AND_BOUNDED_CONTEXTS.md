# System context and bounded contexts

- **Authority:** current system context and runtime boundaries.
- **Source audit baseline:** `main@885a750755c52f284d15427a8ace277149c0dc5e`.
- **Evidence boundary:** directory names and architecture diagrams describe organization/intent; they do not prove a feature is independently deployable, complete or active in production.

## Observed system context

| Boundary | Current evidence | Status boundary |
|---|---|---|
| Flutter client | `lib/main.dart` → `lib/bootstrap/app_bootstrap.dart` → `lib/app.dart` → `ShiftToolsApp`; Flutter owns the interactive application. | Implemented application entry and shell; individual capabilities have separate acceptance status. |
| Application composition | `lib/core/di/app_dependencies.dart` exposes `AppDependencies.production` and factories consumed by `ShiftToolsApp`. | Implemented composition root; the large dependency factory remains a central integration point, not a claim of fully independent feature modules. |
| Feature workflows | `lib/features/` contains import/parser, schedule, employees, shift exchange/pay, documentation, notifications, Google adapters and other workflows. | Mixed maturity; folder presence is not capability acceptance. |
| Legacy/shared client services | `lib/services/`, `lib/models/`, `lib/controller/` and `lib/ui/` remain active import paths in the current shell. | Coexisting with feature folders; migration is incremental and must preserve call sites/data contracts. |
| Shared API | Laravel routes/controllers/services and migrations under `backend/`. Flutter API clients are configured through compile-time origins such as `ORGANIZATION_API_BASE_URL` and Shift Pay configuration. | Backend code and CI are not proof of deployed HTTPS origin, tenant configuration or production operation. |
| External providers | Google Sign-In, Drive, Sheets and Calendar adapters are present in source. | Live OAuth/provider read-write-read-back requires separate authorized test-account evidence. |
| Local persistence | Local repositories, preferences and roster/schedule persistence adapters are used by Flutter workflows. | Adapter-specific behavior; not interchangeable with server tenant persistence or full disaster recovery. |
| Optional AI and notifications | AI support and Web Push client/backend areas exist. | Provider runtime and real-device delivery remain separate acceptance items. |

## Bounded-context map

1. **Identity and access:** authentication, account/session identity, organization authorization and tenant scoping.
2. **Roster ingestion:** source adapters, native workbook/PDF/image evidence, parsing, provenance and review.
3. **Schedule:** canonical assignments, revisions, persistence, templates, validation and approval.
4. **Workforce and shift pay:** employee/workforce context, work confirmation, rule ownership, calculation snapshots and statements.
5. **Shift transactions:** give/receive/exchange lifecycle, authorization, fulfillment and calendar projection.
6. **Integrations:** Google Drive/Sheets/Calendar, Laravel API, optional AI and external notification transports.
7. **Platform delivery and operations:** Flutter platform builds, web publication, backend operations, backup, restore and observability.

These are logical contexts, not claims of separate services or independent deployment units. Google Calendar is an external projection, not roster source of truth. Imported roster data is evidence, not automatically a confirmed assignment. AI output is advisory and never authorization.

## Required diagrams and evidence

Maintain diagrams for system context, client/backend/storage/provider containers, sign-in, roster import/review/confirmation, pay calculation, AI request and calendar-sync sequences. Every diagram element must be labelled implemented, partial, planned or external and link to source/tests or an explicit evidence gap.

## Source entry points

- Client entry: `lib/main.dart`, `lib/bootstrap/app_bootstrap.dart`, `lib/app.dart`.
- Composition: `lib/core/di/app_dependencies.dart`.
- Shell: `lib/ui/app_shell.dart`.
- Feature areas: `lib/features/`.
- Shared legacy areas: `lib/services/`, `lib/models/`, `lib/controller/`, `lib/ui/`.
- API/schema: `backend/routes/`, `backend/app/`, `backend/database/migrations/`.

Update this document only when source ownership or runtime boundaries change; refresh the baseline SHA and evidence links with each substantive audit.
