# Architecture Decision Records

Canonical ADR identifiers are unique and stable. Historical duplicate paths are
kept as short compatibility notices that link to their canonical records.

| ID | Decision | Status |
| --- | --- | --- |
| 0001 | Project structure | Accepted |
| 0002 | State management | Accepted |
| 0003 | Local storage | Accepted |
| 0004 | Calendar sync | Accepted |
| 0005 | Google authentication | Accepted |
| 0006 | Drive file selection | Accepted |
| 0007 | Sheet normalization | Accepted |
| 0008 | Comparison before sync | Accepted |
| 0009 | Managed Calendar events | Accepted |
| 0010 | Sync reliability | Accepted |
| 0011 | Durable history storage | Accepted |
| 0012 | Text-first roster comparison | Accepted |
| 0013 | Block synchronization when shift time is unknown | Accepted |
| 0014 | Multi-source, multi-period roster review | Accepted |
| 0015 | [Timeline persistence, migration, and Drive backup](ADR-0015-timeline-persistence-and-drive-backup.md) | Proposed |
| 0016 | [Shift transaction lifecycle and approval boundaries](ADR-0016-shift-transactions.md) | Accepted; implementation foundations merged |

## Historical path compatibility

- [Former ADR-0012 timeline path](ADR-0012-timeline-persistence-and-drive-backup.md)
  now points to canonical ADR-0015.
- [Former ADR-0013 shift transaction path](ADR-0013-shift-transactions.md)
  now points to canonical ADR-0016.
