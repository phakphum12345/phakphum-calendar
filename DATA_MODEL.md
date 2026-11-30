> **Model status (2026-11-30):** The `ShiftRecord` shape below is a legacy/proposed interchange model, not a complete description of the current canonical schedule aggregate. A matching `ShiftRecord` class exists at `lib/core/models/shift_record.dart`, while the schedule aggregate currently uses separate `Employee`, `ShiftType` and `ShiftAssignment` entities. Source provenance and transaction projection are represented in additional import/transaction models. Do not add a second canonical model or assume every proposed field is persisted. See [Domain rules reconciliation](docs/governance/DOMAIN_RULES_RECONCILIATION_2026-11-30.md).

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
