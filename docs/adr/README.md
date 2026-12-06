# Architecture Decision Records

> Index review baseline: `main` `a5f0f647d3eef42c0385ad035393eb84895728cd` (2026-12-06; PR #330 merged). This index was checked against the current ADR paths and canonical-ID compatibility notices. ADR status is not equivalent to implementation or production acceptance.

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
