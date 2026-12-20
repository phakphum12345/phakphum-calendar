> **Model status (reviewed 2026-12-20):** The `ShiftRecord` shape below is a legacy/proposed interchange model, not a complete description of the current canonical schedule aggregate. A matching `ShiftRecord` class exists at `lib/core/models/shift_record.dart`, while the schedule aggregate currently uses separate `Employee`, `ShiftType` and `ShiftAssignment` entities. Source provenance and transaction projection are represented in additional import/transaction models. Do not add a second canonical model or assume every proposed field is persisted. See [Domain rules and lifecycle contract](docs/domain/DOMAIN_RULES_AND_LIFECYCLES.md) and [Data model and migration policy](docs/data/DATA_MODEL_AND_MIGRATION_POLICY.md).

# Data Model

## ShiftRecord

Proposed fields:

```text
id
spreadsheetId
sheetId
sourceCell
sourceRow
sourceColumn
date
category
period
startDateTime
endDateTime
originalOwner
actualWorker
transferFrom
transferTo
relationshipType
status
backgroundColor
rawValue
syncId
warnings
```

## RelationshipType

Proposed values:

```text
own
other
received
givenAway
majorExchange
clinicExchange
borrowedFree
borrowedPaid
unknown
```

## ShiftStatus

Proposed values:

```text
valid
warning
blocked
removed
```

## CalendarDiff

```text
toAdd
toUpdate
toDelete
unchanged
blocked
```

## Sync ID

Recommended deterministic composition:

```text
spreadsheetId | sheetId | sourceCell | date | category | period
```

The final implementation should hash or safely encode this value before storing it in
Google Calendar extended properties.


## Status of this sketch

This file is a historical conceptual `ShiftRecord` proposal, not the canonical persisted schema. Current schedule persistence uses the versioned `shift-tools.canonical-schedule` envelope; transaction participants/transfers/events and shift-pay snapshots/statements/corrections are stored separately. See [Domain rules and lifecycle contract](docs/domain/DOMAIN_RULES_AND_LIFECYCLES.md) and [Data model and migration policy](docs/data/DATA_MODEL_AND_MIGRATION_POLICY.md). Do not implement this sketch as a competing table or assume every listed field exists on Dart `ShiftAssignment`.
