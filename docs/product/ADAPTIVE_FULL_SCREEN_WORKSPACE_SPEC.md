# Adaptive Full-Screen Workspace — Product and UX Specification

> Status: target specification. This document records desired behavior; it does not claim that any listed capability is implemented or tested.

## 1. Purpose and goals
Make every app page use the available screen efficiently. The workspace should feel like a coherent, resizable work surface, with the roster as the dominant surface when a roster view is active. Apply the same responsive principles to navigation, import, calendar, reports, settings, organization tools, documentation and all other existing routes.

- Expand useful content to nearly the full viewport while respecting safe areas, system UI and browser/desktop chrome.
- Collapse navigation and secondary controls without losing place, filters or unsaved work.
- Make wide/long rosters practical with sticky headers, frozen identity columns, controlled scrolling, density and zoom.
- Support touch, mouse, keyboard, screen readers, narrow screens and resized desktop windows.
- Preserve all existing business rules, data, authorization, persistence and Calendar synchronization semantics.

## 2. Non-goals and invariants
- This is not permission to redesign roster schemas, parsing, shift/pay calculations, organization authorization or Google Calendar sync.
- A layout preference must never mutate roster records.
- Hidden/collapsed panels are not deleted or disabled; their contents remain reachable.
- No layout action may infer import confirmation, transaction approval, save or Calendar write.
- Navigation visibility is not authorization; existing permission checks remain authoritative.
- Do not claim implementation based on this specification alone.

## 3. Shared workspace anatomy
Use a common page shell. A page may omit regions it does not need, but must not create duplicate navigation or actions.

1. Application navigation — expanded, compact rail or drawer.
2. Page identity/context — page title, selected month/workspace and important status.
3. Primary actions — frequent actions for the current page.
4. Secondary toolbar — import sources, view controls, export and less frequent actions; collapsible as a group.
5. Search and filters — page-relevant search, date range, department, location, person and status.
6. Summary/status strip — concise counts, warnings, sync and validation status; no oversized fixed-height banner.
7. Main work surface — roster grid, calendar, editor, report or document; consumes remaining width/height.
8. Inspector/details — optional contextual pane, resizable/collapsible where useful.
9. Transient feedback — accessible progress, errors and confirmation prompts.

On small screens these regions may stack or move into drawers/sheets. Preserve logical order and discoverability.

## 4. Navigation and tabs
- Primary navigation supports expanded, compact and hidden/drawer modes.
- Tab rows scroll horizontally when needed; do not shrink labels until unreadable.
- Provide a clear collapse/expand control. In collapsed mode retain current-page identity and an obvious reopen action.
- Never hide the active page without selecting a replacement.
- Closing a tab/view is distinct from collapsing navigation.
- Protect dirty/unsaved state with confirmation or recoverable drafts; never silently discard edits.
- Support keyboard focus, logical tab order, selected-state semantics and accessible labels.
- Pin/reorder/recent-view restoration are optional enhancements, not prerequisites for responsive navigation.
- Persist presentation preferences per user/device as appropriate. Do not sync private device layout preferences to an organization without a separately approved contract.

## 5. Full-screen and responsive behavior
- Main work surface flexes to use available viewport after safe areas and required chrome.
- Avoid fixed heights that leave the primary task in a small portion of the screen.
- Use available width/height and content constraints, not assumptions about one device model.
- Support portrait/landscape, browser and desktop resize, display scaling and virtual keyboard/IME insets.
- On mobile, place secondary controls in drawers/sheets or compact tool groups while keeping task context visible.
- Avoid nested scroll regions; where independent scrolling is necessary, make boundaries obvious and preserve access to page controls.
- Respect iOS safe areas and browser viewport changes.
- Focus mode may hide nonessential chrome but must provide an obvious exit and preserve state.

## 6. Roster-grid ergonomics
- Grid is the dominant surface and expands to available space.
- Keep date/header rows sticky during vertical scroll and staff/name identity column frozen during horizontal scroll where technically feasible.
- Make horizontal/vertical scrolling predictable and avoid accidental page movement.
- Provide compact, comfortable and spacious density presets.
- Provide zoom presets (e.g. 70%, 85%, 100%, 125%) and reset. Screen zoom must not alter stored values or exports/print unless explicitly specified.
- Allow bounded row/column resizing with usable hit targets and reset-to-default behavior; resizing is presentation only.
- Long names, locations and shift labels must remain inspectable, including accessible full values.
- Preserve selection and scroll position across non-destructive filter/panel changes where possible.
- Large schedules must remain usable; virtualization/pagination must preserve editing, selection and accessibility.

## 7. Search, filters and import controls
- Keep search and frequent filters easy to reach; group advanced filters in a clearly labeled collapsible panel.
- Show active-filter count and a one-step clear/reset action.
- Collapsing navigation or changing density must not unexpectedly reset filters or selected date.
- Group supported import sources consistently (Google Sheets, Excel/CSV/files, clipboard image, camera, etc.); only show actions supported on the current platform.
- Preserve import stages: source selection → extraction/recognition → mapping → diagnostics → preview → explicit confirmation → save.
- A clipboard image used for recognition/comparison is analysis input only; it must not be silently embedded as roster content.
- Layout changes must not hide provenance, duplicate/missing/out-of-order date diagnostics or confirmation requirements.

## 8. Optional productivity enhancements
Sequence these after the shared shell and grid fundamentals:
- Per-device preferences for navigation, density, zoom and visible panels.
- Focus mode.
- User-controlled freeze panes and adjustable dimensions.
- Pin/reorder/restore recent views.
- Keyboard shortcuts for navigation, search and common grid actions.
- Quick filters and saved views with visible active-filter state.
- Undo/redo and change history only where an operation has a safe, auditable inverse. Never promise undo for irreversible external Calendar actions without a compensating transaction design.

## 9. Accessibility and input
- All controls work by keyboard and touch; never rely on hover alone.
- Provide visible focus, sufficient contrast, meaningful labels, selected/expanded state and screen-reader announcements.
- Respect text scaling; essential actions must not be clipped.
- Touch targets must be reliable on mobile.
- Drag/resize/reorder must have a non-drag alternative.
- Respect reduced-motion preferences.

## 10. State and persistence
Separate presentation state from business state.

**Presentation state:** navigation/toolbar collapsed, density, zoom, panel dimensions, pinned views and focus mode.

**Business state:** roster cells, assignments, shift transactions, approvals, import drafts, sync state and calendar event identifiers.

- Store presentation preferences locally per device with versioning and safe defaults unless a separately approved sync contract exists.
- Business state continues through existing repositories/services and authorization.
- Do not persist intermediate drag/resize values as business data.
- Invalid/obsolete preferences fall back safely to defaults.
- Preserve unsaved drafts and dirty-state indicators through reflow, tab changes, orientation changes and resize.

## 11. Performance and reliability
- A presentation-only preference must not rebuild the entire application/grid unnecessarily.
- Scrolling/resizing remains responsive on large schedules.
- Prevent overflow, clipped controls, unbounded constraints and competing scroll controllers.
- Loading, empty, offline, permission-denied and error states use the same responsive shell.
- Failed preference persistence must not block page access or corrupt business data.

## 12. Security and privacy
- Hiding a button is never access control.
- Every action remains protected by existing authorization checks.
- Do not expose another user's private layout preferences or local drafts.
- Do not transmit layout telemetry or roster contents to a new service without privacy review.

## 13. Delivery sequence
1. **Audit:** inventory every route/page, shared shell, duplicate toolbar, fixed dimension, nested scroll view and platform constraint.
2. **Shared shell:** implement responsive full-height/full-width composition, safe areas and collapsible/scrollable navigation.
3. **Page adoption:** migrate roster, import, calendar, reports, settings, organization/admin, documentation and every other existing section without domain changes.
4. **Grid ergonomics:** sticky/frozen areas, density, zoom and bounded resizing.
5. **Productivity:** focus mode, saved views, shortcuts and safe undo/redo.
6. **Validation:** run acceptance matrix across supported platforms and retain before/after screenshots.

Deliver reviewable, dependency-aligned changes. Do not merge while required checks fail, remain pending, are cancelled or unknown.

## 14. Definition of done
Every existing page is inventoried and either migrated or documented as an exception; responsive, accessibility and regression acceptance pass; business behavior is unchanged; and exact commit, CI and deployment evidence is recorded. This document alone is not implementation evidence.
