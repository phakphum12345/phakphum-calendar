# Architecture Decision Records

> Index review baseline: `main` `919a370c6242eeda6ac71bb83a610709a459b3c4` (2026-12-06; PR #342 merged). This index was checked against the current ADR paths and canonical-ID compatibility notices. ADR status is not equivalent to implementation or production acceptance.

Canonical ADR identifiers are unique and stable. Historical duplicate paths are
kept as short compatibility notices that link to their canonical records.

| ID | Decision record |
| --- | --- |
| 0001 | Project structure |
| 0002 | State management |
| 0003 | Local storage |
| 0004 | Calendar sync |
| 0005 | Google authentication |
| 0006 | Drive file selection |
| 0007 | Sheet normalization |
| 0008 | Comparison before sync |
| 0009 | Managed Calendar events |
| 0010 | Sync reliability |
| 0011 | Durable history storage |
| 0012 | Text-first roster comparison |
| 0013 | Block synchronization when shift time is unknown |
| 0014 | Multi-source, multi-period roster review |
| 0015 | [Timeline persistence, migration, and Drive backup](ADR-0015-timeline-persistence-and-drive-backup.md) — Proposed |
| 0016 | [Shift transaction lifecycle and approval boundaries](ADR-0016-shift-transactions.md) — Accepted; implementation foundations merged |

## Historical path compatibility

- [Former ADR-0012 timeline path](ADR-0012-timeline-persistence-and-drive-backup.md)
  now points to canonical ADR-0015.
- [Former ADR-0013 shift transaction path](ADR-0013-shift-transactions.md)
  now points to canonical ADR-0016.

## Other accepted scope decisions

- [Read-only roster table import scope](ORGANIZATION_SCHEDULE_SHARING_AND_MIGRATION.md) — accepted clarification that existing import flows may read an authorized roster source, but this does not create organization-owned Schedule storage or source write-back. The file path is a legacy name, not an organization-sharing contract.
