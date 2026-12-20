# Architecture Guide

> **Summary / navigation:** the current architecture authority is [System context and bounded contexts](../architecture/SYSTEM_CONTEXT_AND_BOUNDED_CONTEXTS.md) and [Module boundaries and dependency rules](../architecture/MODULE_BOUNDARIES_AND_DEPENDENCY_RULES.md). This wiki page remains a concise data-flow overview; source code and tests establish actual behavior.

## เป้าหมาย

Phakphum Calendar นำเข้าตารางเวร ตรวจสอบความถูกต้อง ให้ผู้ใช้ทบทวนและยืนยันผลก่อนบันทึกหรือซิงก์ โดยรองรับหลายรูปแบบแหล่งข้อมูลและหลายรูปแบบการทำงาน

## Data Flow

```text
Source files / Google Drive / Google Sheets
        ↓
Source adapters and provenance
        ↓
Roster parsing and context analysis
        ↓
Relationship / rule evaluation
        ↓
Review, diagnostics and explicit confirmation
        ↓
Canonical Schedule and revision history
        ↓
Calendar sync plan and authorized provider gateway
```

## Feature boundaries

- Roster ingestion and parsing
- Schedule, persistence and templates
- Workforce, employees and shift pay
- Shift transactions
- Calendar synchronization and history
- Identity, organization and tenancy
- Documentation, notifications and optional AI assistance

These are logical feature areas, not proof of separate deployable services. See the canonical architecture documents for current source entry points and migration limits.

## Dependency rule

Presentation → Application → Domain; infrastructure implements domain contracts. Existing shared services and shell code remain active until callers and tests demonstrate safe migration.

## Reliability rules

- Preserve source provenance and user-confirmed settings.
- Do not guess ambiguous dates, people, shifts or transaction states.
- Preview and explicitly confirm external writes.
- Enforce tenant authorization on the server.
- Treat CI, installed-app, live-provider and production evidence as separate acceptance levels.
