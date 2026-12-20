# Module boundaries and dependency rules

- **Authority:** target dependency rules plus observed migration boundary.
- **Source audit baseline:** `main@885a750755c52f284d15427a8ace277149c0dc5e`.
- **Status:** mixed modular architecture; do not describe the repository as fully migrated Clean Architecture.

## Intended dependency direction

- Presentation → Application → Domain.
- Infrastructure implements domain-facing contracts.
- Domain entities, policies and calculations must not depend on Flutter widgets, HTTP, databases or provider SDK payloads.
- Cross-feature collaboration should use explicit application/domain contracts rather than reach into another feature's private implementation.

## Observed composition and migration state

| Area | Source evidence | Interpretation |
|---|---|---|
| Startup | `lib/main.dart` calls `runShiftToolsApp()` from `lib/bootstrap/app_bootstrap.dart`. | Startup is separated from application composition. |
| Application composition | `lib/app.dart` accepts injectable controller/dependencies and defaults to `AppDependencies.production()`. | Supports test injection and one primary composition path. |
| Dependency factory | `lib/core/di/app_dependencies.dart` (1,052 lines at baseline) wires repositories, gateways, services and feature controller/workflow factories. | Central composition is implemented but large; do not duplicate registrations in widgets or create a second service locator. |
| Presentation shell | `lib/ui/app_shell.dart` (6,783 lines at baseline) imports many feature pages/controllers as well as `models/` and `services/`. | The shell remains a large integration surface; feature folders do not yet imply complete presentation isolation. |
| Domain | `lib/domain/entities/`, `repositories/`, `services/`. | Canonical contracts exist; audit each feature before assuming every behavior is routed exclusively through them. |
| Feature modules | `lib/features/*` with application/domain/infrastructure/presentation areas in varying combinations. | Uneven migration maturity. Inventory public APIs, callers, tests and runtime wiring before moving or deleting code. |
| Legacy paths | `lib/controller/`, `lib/models/`, `lib/services/`, `lib/ui/`. | Still active. Preserve compatibility and user data while migrating incrementally. |
| Backend | `backend/routes/`, `backend/app/`, `backend/database/migrations/`. | Server-side authorization and migrations are separate from client module boundaries. |

## Rules for changes

1. Add new business behavior to the owning domain/application feature; do not put policy in widgets.
2. Keep provider SDK calls behind infrastructure adapters and explicit authorization/scopes.
3. Keep repositories and services injectable through `AppDependencies`; tests may supply fakes/stubs.
4. Do not add a second global service locator or parallel dependency container.
5. Before moving a legacy service, enumerate symbols, imports, call sites, runtime registrations, data formats and tests.
6. Avoid cross-feature imports of private implementation. Introduce a narrow public contract when needed.
7. Do not delete a legacy implementation solely because a similarly named feature folder exists.
8. Migrations and persistence adapters must preserve schema, revisions, audit and rollback behavior.
9. Treat backend authorization as authoritative; hiding a UI control is not access control.
10. Update module ownership and architecture diagrams only after source and regression evidence confirm the new boundary.

## Follow-up audit

The next source-level architecture pass should generate a symbol/import/call-site graph for the largest integration surfaces (`app_shell.dart`, `app_dependencies.dart`, shared services and feature controllers), compare it with test coverage, and propose narrow extractions. No refactor or deletion is authorized by this documentation audit alone.
