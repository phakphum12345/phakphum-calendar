# Central Shift Code Registry

## Purpose

This is a source-backed seed catalogue for recognizing shift-code labels found in public roster templates. It is not a universal code dictionary and it does not authorize automatic conversion of an unfamiliar code into a live shift assignment.

Machine-readable entries live in [`assets/data/shift_code_registry.json`](../../assets/data/shift_code_registry.json).

## Supported source layout families

The registry is intended to support code interpretation across several workbook shapes, while keeping layout parsing separate:

1. **Employee × date grid** — one employee per row; each date cell contains a shift code such as E/L/N/OFF/AL.
2. **Shift legend + employee grid** — a separate legend maps codes to names, start/end times and breaks.
3. **Shift-row/date grid** — shift category is represented by a row and cells contain employee names; this is the existing PHakphum Calendar monthly-roster parser model.
4. **Record/list table** — one row per assignment with date, employee, location, start, end, break and notes.
5. **Rotating-cycle grid** — a repeating sequence such as 4-on/4-off or a 4-team offset cycle.
6. **Healthcare/local legend** — local one-character or symbolic codes, which may represent duties, leave, availability or administrative states.

The code registry does not by itself parse all six layouts. Each layout needs a dedicated structural adapter that emits the same reviewable source-assignment representation.

## Interpretation and safety rules

- Preserve the original code exactly, including case, punctuation and leading/trailing whitespace evidence.
- Do not assume code uniqueness across organizations, worksheets, sites, departments or time periods.
- A code's meaning is scoped by its source legend/profile. For example, `L` can mean Late or Leave; `A` can mean Morning or Afternoon.
- Do not infer start/end times from a code unless a source legend or user-confirmed mapping provides them.
- Treat OFF, WO, RDO, leave, sickness, training, on-call, overtime and availability as distinct semantic categories.
- Unknown or conflicting codes must be shown in the import review and require explicit user mapping.
- A registry match is a suggestion, not approval to create a canonical Schedule assignment.
- Preserve source workbook fingerprint, worksheet, cell address, original label and source profile through review.
- Reading/importing must never write back to the source workbook or Google Sheet.

## Seed coverage

The initial catalogue contains sourced examples for:

- Work shifts: E, L, N, D, M, A, B, C, G, D7, E15, N23, 12D, 12N.
- Rest: OFF, O, X, WO, RDO.
- Leave/absence: AL, VAC, H, L, SICK, S, BH, TOIL.
- Other states: OT, on-call `%`, training T/e, availability `=`, site-specific `-`.
- Thai roster examples: ช, บ, ด, ห, ล; PHakphum Calendar defaults: ช, ก, บ, ด.

The same literal code may intentionally appear in more than one entry when sources give it different meanings. Consumers must resolve by source profile and workbook legend rather than taking the first match.

## Source register

| Source | Formats / evidence |
|---|---|
| [Squadra rota templates](https://www.squadraplanning.com/en/rota-template) | Weekly time-based, monthly person-by-day code grid, four-team rotating cycle; early/late/night, off, annual leave and sickness. |
| [Cohesyve work schedule](https://www.cohesyve.com/templates/work-schedule-template) | Employee rows by weekday; E/L/N/OFF/AL example. |
| [Emplotec duty roster](https://www.emplotec.com/templates/duty-roster-format) | Shift coverage and employee duty tables; G/A/B/C/N/WO/OFF/L/H examples with site-specific times. |
| [Clockestra healthcare schedule](https://www.clockestra.com/tools/healthcare-schedule-template) | Healthcare employee/date grid; D7/E15/N23/12D/12N/OFF/VAC/OT. |
| [RosterElf UK templates](https://www.rosterelf.com/uk/free-rota-templates) | Weekly/monthly employee grids; AL/BH/SICK/TOIL and day/evening/night. |
| [InShift rota templates](https://inshift.app/en/rota-template/) | Monthly, rolling, night and care-home rotas; E/L/M/N/O/AL/RDO examples. |
| [OrgFlow shift templates](https://orgflow.tech/en/tools/shift-template/) | Monthly grid; D/N/OFF/Leave and M/A/N/OFF/Leave examples. |
| [Workbami shift schedule](https://workbami.com/templates/shift-schedule/) | Employee/date grid with a separate shift legend; D/E/N/OFF. |
| [Interactive Code staff rota](https://interactivecode.co.uk/templates/staff-rota-template) | Weekly grid and absence/cover table; E/L/N/X/H. |
| [Baptist Health nursing schedule legend](https://hhmagnet.baptisthealth.net/transformational_leadership/TL5/sup_attachments_and_reference_docs/TL5_05.PDF) | Specialized local nursing codes including shift times, requested off, sitter, PTO, callback, education, FMLA, sick PTO, leave, on-call and orientation. |
| [TarangVane Thai shift schedule](https://tarangvane.com/guides/shift-schedule-excel-template/) | Thai monthly employee/date grid; ช/บ/ด/ห/ล examples. |
| [ComSiam staff roster guide](https://comsiam.com/staff-roster-excel/) | Employee/date grid and Shift_Code master; D/E/N/O/L/R examples, including relief duty. |
| [Nurse Flow manual](https://nurse-flow.com/public/manual.php) | Thai nursing calendar labels and special OT/on-call indicators; no universal literal symbols inferred. |
| [PHakphum Calendar README](https://github.com/phakphum12345/phakphum-calendar/blob/main/README.md) | Existing app defaults ช/ก/บ/ด; local defaults, not universal translations. |

## Evidence limits

This seed is based on public template descriptions and legends visible on the cited pages. The external XLSX binaries have not yet been ingested and run through PHakphum Calendar's parser. Therefore these are **source-documented code examples**, not claims of end-to-end workbook compatibility. The registry must grow from inspected workbook fixtures and user-confirmed organization mappings.

## Next implementation stages

1. Add format adapters for employee-by-date code grids and record/list tables without changing the existing shift-row/date-grid behavior.
2. Read workbook legend/settings sheets and build a source-scoped code profile.
3. Match exact source codes to this registry, then ask for confirmation when ambiguous or unknown.
4. Show code, meaning, category, time, source sheet/cell, confidence and unresolved warnings in Preview.
5. Add real XLSX fixtures from multiple public template sources and assert exact import output, including overnight shifts, leave, rest, rotating cycles, merged cells and formula-dependent values.
6. Only after fixture-backed validation, enable automatic suggestions in the user-facing import flow.
