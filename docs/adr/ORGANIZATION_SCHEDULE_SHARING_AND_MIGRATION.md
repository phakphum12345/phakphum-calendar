# ADR: Read-Only Roster Table Import Scope

> **Legacy filename clarification:** This file's path was inherited from an earlier branch/PR label. The decision recorded here is **read-only roster-table import scope**, not an organization-owned Schedule sharing or migration contract. The accepted decision explicitly excludes organization Schedule storage/write-back. Use the title and body below as the decision; do not infer scope from the filename.


**Status:** Accepted scope clarification — reuse the existing roster import flow; no new organization Schedule code is authorized.
**Historical baseline:** `main` `d16319bd0df1fbc6a24ba1e1e2fefa3a06219fb2`  
**Current source spot-check:** `main` `919a370c6242eeda6ac71bb83a610709a459b3c4` (2026-12-06)
**Scope:** Read roster tables as import sources. Do not create an organization-owned Schedule persistence or write-back feature.

## 1. Decision

The required organization-facing capability is limited to reading an authorized duty-roster table as an input to the existing import workflow.

- Users with access to the relevant roster source may read the table data needed for import.
- Reading/importing a source table does not grant permission to edit, overwrite, delete, or write data back to that source.
- Import output continues through the existing reviewed import and Schedule persistence behavior. Do not introduce a second organization Schedule store merely to read the source table.
- Do not add organization Schedule API routes, database tables, import-journal tables, Flutter scope selectors, or new role-based write paths for this requirement.
- Preserve the current personal Schedule contract, local data, account isolation, and existing import validation/review safeguards.
- Do not infer that Google Calendar synchronization or source-table access means the canonical Schedule has been persisted.

## 2. Access boundary

The access decision is source-table read access only. It is not an approval for shared Schedule write access.

| Capability | Decision |
|---|---|
| Read an authorized roster table for import | Allowed within the existing source access rules |
| Parse/preview roster rows and dates | Use the existing import pipeline |
| Review and approve an import using existing app behavior | Use existing workflow and safeguards |
| Write changes back to the source roster table | Not authorized |
| Create/update/delete an organization-owned Schedule | Out of scope |
| Add organization Schedule APIs, storage, or client scope code | Not required; do not implement |
| Change personal Schedule ownership or migrate local data | Not authorized |

Existing organization membership roles must not be expanded or reinterpreted as Schedule write permissions by this decision. Source access remains governed by the existing provider/source permissions. Where a source cannot be read under current permissions, report that access failure; do not bypass it or fall back to another user's data.

**Verified Google Sheets limitation:** `GoogleSheetsImportDataSource.readMetadata` calls `SpreadsheetOwnershipVerifier.requireCurrentAccountOwnership` before invoking the read-only `SheetsGateway.readSpreadsheet`. The production verifier delegates to `DriveOwnershipGateway.requireOwnedSpreadsheet`, and `google_sheets_import_data_source_test.dart` explicitly rejects a spreadsheet owned by another account before reading it. Therefore a Google Sheet merely shared with the signed-in account is not currently accepted by this Google Sheets import path, even if the provider grants viewer access. This decision does not authorize changing that ownership check or adding shared-sheet support.

**No-code alternative already present:** the local roster file picker accepts `.xlsx`, `.csv`, `.tsv`, and `.txt`. A roster owner can provide an exported/downloaded file through the existing file-import path, subject to the existing file-size/cell limits and import review. This reads a copy; it does not write back to the source Google Sheet.

## 3. Import invariants

- Keep the source roster table read-only.
- Preserve source workbook identity, sheet, row/column provenance, date values, and import validation evidence according to the existing import contract.
- Parse all relevant row/column dates before assigning people; do not silently fill missing dates or discard duplicate-date evidence.
- Keep preview/review and explicit approval before committing imported Schedule data.
- Preserve existing conflict, revision, journal, recovery, and account-isolation behavior.
- A failed, partial, or ambiguous read/import must not be reported as a completed import.
- Do not add a new backend dependency or require a deployment for this read-only requirement.

## 4. Implementation boundary

This ADR is a scope decision, not a request for a new feature implementation. Reuse and verify existing roster-source readers and import workflow. Any future request to write to a source table or persist organization-owned canonical Schedules requires a separate product decision and reviewed design; it is not implied here.

## 5. Verification evidence required

Verified implementation evidence on the reviewed main baseline:
- `GoogleSheetsImportDataSource` reads spreadsheet metadata and worksheet grid data through `SheetsGateway`; its source adapter exposes no write method.
- `SpreadsheetOwnershipVerifier` currently requires ownership by the signed-in account; the test rejects another account's sheet before data read.
- `LocalRosterFileService` already accepts XLSX/CSV/TSV/TXT files for the existing local import workflow.
- `GridRosterImportWorkflow` already has scan → review → conversion → journal → canonical Schedule save stages, including conditional revision checks and read-back verification; source-table write-back is not part of this workflow.

Before describing the existing flow as sufficient, verify the current implementation and tests for:
- authorized source-table read access;
- read-only behavior (no source write/delete calls);
- import preview and explicit approval;
- date parsing, duplicate/missing date handling, and source provenance;
- preservation of existing personal Schedule data and account isolation;
- accurate failure reporting for inaccessible or malformed source tables.

No new code is required unless this verification finds a concrete defect in the existing import behavior. Any such defect must be reported separately with a minimal, evidence-backed fix proposal.


> **Scope boundary:** The owner-only check described below belongs to `GoogleSheetsImportDataSource` (the Import Excel Google Sheets source adapter). Do not generalize it to every Google Sheets path: `AppController.loadRoster()` is a separate route that reads `SheetSnapshot`s through `SheetsService` and combines legacy and monthly parser outputs. That separate parser route is documented in [Grid Import Review Workflow](../GRID_IMPORT_REVIEW_WORKFLOW.md).
