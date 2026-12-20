# Shift Tools Architecture

> **Authority note (2026-12-20):** Current system context and module-boundary rules live in [System context and bounded contexts](docs/architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md) and [Module boundaries and dependency rules](docs/architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md). This root file is a concise architectural overview. Its layer model describes intended dependency direction; it must not be read as proof that all features have completed migration.

## Overview

Phakphum Calendar is a cross-platform Flutter application for importing, validating, reviewing, generating and synchronizing staff schedules. The current codebase combines feature-oriented workflows with established shared services and UI. Migration toward narrower boundaries is incremental.

## Intended layers

- **Domain:** canonical entities, repository contracts and framework-independent rules.
- **Application:** use cases, orchestration, workflow coordination and validation.
- **Features:** bounded capability areas with application/domain/infrastructure/presentation code where implemented.
- **Presentation:** Flutter shell, pages, controllers and widgets.
- **Infrastructure:** local persistence, HTTP/Laravel clients, Google adapters and optional provider integrations.

## Observed implementation boundary

- Startup: `lib/main.dart` → `lib/bootstrap/app_bootstrap.dart` → `lib/app.dart`.
- Composition: `lib/core/di/app_dependencies.dart` via `AppDependencies.production()`.
- Shared shell: `lib/ui/app_shell.dart`.
- Canonical domain contracts: `lib/domain/`.
- Feature workflows: `lib/features/`.
- Active legacy/shared paths: `lib/controller/`, `lib/models/`, `lib/services/`, `lib/ui/`.
- Shared backend: `backend/routes/`, `backend/app/`, and `backend/database/migrations/`.

The shell and dependency composition remain large integration points. A feature directory does not by itself establish an isolated bounded context, independent deployment or full Clean Architecture compliance.

## Dependency direction

Presentation should call application contracts; application should depend on domain; infrastructure implements ports. Domain code must not depend on Flutter UI or external provider payloads. Tests and imports establish actual compliance, not diagrams alone.

## Safety and migration

Keep external writes previewable, explicitly confirmed, authorized and auditable. Preserve user data and public contracts during module extraction. Before removing legacy code, inspect all callers, registrations, tests and persistence compatibility. See the canonical architecture documents above for current evidence and follow-up audit requirements.
