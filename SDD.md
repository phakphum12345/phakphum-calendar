# Software Design Description

> **Historical concise design summary.** Current system context and observed migration boundaries are maintained in [docs/architecture](docs/architecture/README.md). This file preserves the original layered design shorthand and is not an implementation inventory.

## Intended layers

### Presentation
Flutter screens, widgets, navigation and view state.

### Application
Use cases such as selecting roster files, comparing rosters, previewing synchronization, confirming synchronization and loading dashboards.

### Domain
Canonical schedule/shift entities, relationships, validation rules, diff models and repository interfaces.

### Infrastructure
Google Sign-In, Drive Picker, Sheets and Calendar adapters, secure storage, local persistence and logging.

## Dependency direction

```text
Presentation -> Application -> Domain
Infrastructure -> Domain interfaces
```

The intended dependency direction is a rule for new and migrated code. The current repository still has active shared `controller/`, `models/`, `services/` and `ui/` paths; inspect source imports and tests before claiming a feature has fully migrated.

## Primary use cases

- Import and validate a roster while preserving source evidence.
- Review and explicitly confirm normalized schedule changes.
- Persist confirmed schedule state and retain revision/audit history.
- Build and preview calendar changes before authorized provider writes.
- Reconcile shift transactions and compensation evidence against canonical assignments.
