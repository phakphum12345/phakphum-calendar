# User journeys and capability boundaries

- Status: canonical user-journey contract.
- Reviewed: 2026-11-30.
- Baseline: `main` `66212a4c0ceeea14f7e2b64d2a2d5b2285b60ac8`.
- Parent contract: [Product scope and operating modes](PRODUCT_SCOPE_AND_USER_MODES.md).

## 1. Journey state model

Every user-visible capability must expose one honest state:

| State | Meaning | UI behavior |
|---|---|---|
| Available locally | Core action works without remote service | Allow use; explain local storage/backup boundary |
| Requires sign-in | Identity is needed before the action | Explain why and request only required scopes |
| Requires organization membership | User must be an active member of the selected tenant | Offer join/request flow; do not imply sign-in is enough |
| Requires organization role | Current role is insufficient | Explain permission boundary; do not show a working-looking mutation control |
| Requires consent | Provider access has not been granted or scope is missing | Explain provider and requested scope before consent |
| Requires provider/configuration | External API, endpoint, secret or runtime is not configured | Show setup state and keep unrelated local workflows usable |
| Needs review | Data is ambiguous, incomplete or conflicts with current state | Show evidence and the smallest affected scope; do not guess |
| Planned | No verified implementation is available | Do not present as available functionality |
| Temporarily unavailable | A previously available dependency is currently failing | Preserve user data and offer safe retry/recovery |

A button, route, feature flag or API endpoint by itself does not move a capability to Available.

## 2. Personal roster journey

**Goal:** manage personal schedules without requiring organization membership.

1. Open the app and enter the personal workspace.
2. Create/select a schedule or import a local roster.
3. Select a workbook/sheet or delimited source.
4. Inspect source structure, date headers, department sections and employee/shift mappings.
5. Review diagnostics and correct ambiguous mappings.
6. Confirm import; preserve source provenance and target revision.
7. View and edit daily, weekly, monthly or yearly schedules as supported.
8. Review history, compare changes, restore a safe prior revision or export.
9. Configure personal shift templates and personal pay rules when those capabilities are enabled.
10. Connect Google only when the user chooses a Google-backed source or calendar action.

**Acceptance:** a local-only journey must remain useful when Google OAuth, backend API, AI provider or notification worker is unavailable. No local action may silently become a remote write.

## 3. Organization journey

**Goal:** work with shared schedules and policies under a specific tenant.

1. Sign in using a supported identity flow.
2. Create an organization or request membership in an existing one.
3. Select the organization and department context.
4. Receive an explicit active membership and role.
5. View only data authorized for that organization and role.
6. Create/import/review schedules under organization ownership.
7. Perform allowed member, schedule, transaction or policy actions.
8. Review audit/history and deactivate membership when access should end.

**Acceptance:** authentication and authorization are separate. The server must enforce tenant and role boundaries for every organization endpoint. A user must not gain access by changing a client-side organization ID. Deactivation revokes future access but retains historical records and references.

## 4. Linked personal + organization journey

**Goal:** use personal and organization contexts without mixing ownership.

1. Keep personal workspace and organization workspace identities distinct.
2. Select the owner/context before creating or editing a record.
3. When a calculation or assignment may use both personal and organization pay rules, show the available sources and configured precedence.
4. Resolve exactly one source for the assignment; if precedence is require-selection, stop and ask the user.
5. Display the selected source and organization ID in calculation evidence.
6. Never copy personal records into an organization or vice versa without an explicit, authorized transfer workflow.

This journey does not assert that the whole application currently has a global Hybrid mode selector. The existing `ShiftPayMode.hybrid` is specifically a shift-pay rule-source mode.

## 5. Roster import and review journey

1. Choose local file or authorized Google source.
2. Select worksheet and schedule period where needed.
3. Preserve original source coordinates and raw values before normalization.
4. Discover all relevant date headers before associating people or shifts.
5. Report blank, malformed, duplicate, missing, out-of-order and ambiguous date headers with source coordinates.
6. Keep a blank source date column in the provenance model; never invent a date or slide adjacent cells to another day.
7. Isolate section-local errors. A malformed X-OPD section must not make a valid PORTABLE section unusable.
8. Allow local correction and revalidation of affected scope.
9. Present candidate assignments, unresolved items and conflicts.
10. Require explicit confirmation before persistence.
11. Persist with revision/concurrency checks and an import journal/recovery path.
12. Preserve accepted overrides and history during later imports.

**Failure behavior:** if a section cannot be safely interpreted, mark that section as needing review. Do not globally lock all shifts or disable unrelated valid tables. Only a demonstrated whole-file integrity failure may justify rejecting the whole workbook, and the diagnostic must explain why.

## 6. Calendar synchronization journey

1. Confirm user identity, selected calendar and provider scopes.
2. Compare canonical schedule state with managed calendar event state.
3. Show exact additions, updates, deletions and conflicts.
4. Confirm the operation set.
5. Execute idempotently with stable event IDs and durable per-operation outcomes.
6. If partial failure occurs, retain the operation history and resume safely.
7. If provider sync token is invalid, perform the documented full-resync recovery rather than treating the old cursor as valid.
8. Reconcile external changes without silently discarding user overrides or transaction state.

A calendar event is a projection. It does not by itself prove that a give-up/receive/exchange was accepted or fulfilled.

## 7. Shift transaction journey

For each transaction, identify the requester, current owner, receiving/actual worker, counterparty, affected assignment, effective date, approval state and fulfillment evidence.

- **Give-up:** owner offers/releases a shift under the configured workflow; the system must distinguish offered, accepted/assigned and fulfilled states.
- **Receive:** receiving worker accepts/receives a shift; the effective schedule must identify the actual worker without destroying original source ownership.
- **Exchange:** both sides of the exchange must be represented and validated as one linked transaction.
- **Exchange-and-return:** represent the initial exchange and the agreed return obligation as linked, separately verifiable legs.

No transaction is considered complete solely because a calendar event was created. Rejected, cancelled, expired and conflicted transactions must remain distinguishable and auditable.

## 8. Shift-pay journey

1. Configure engagement relationship, compensation basis and payment frequency as separate dimensions.
2. Select the rule source mode: personal, organization or hybrid.
3. If organization is selected, verify active membership and permission to read/use that organization's rules.
4. If hybrid is selected, apply organization-first, personal-first or require-selection precedence.
5. Resolve one source per assignment and preserve the source/rule version in the calculation.
6. Confirm actual work using approved evidence; a planned roster is not completed work.
7. Calculate eligible amounts, retain inputs/rounding/policy evidence and show unresolved items.
8. Review/issue the statement.
9. Correct an issued statement by creating a correction record, not silently rewriting the original snapshot.

## 9. AI assistance journey

1. Explain what data will be used and whether it leaves the device.
2. Obtain consent before transmitting personal or organization roster data to an external provider.
3. Enforce the user's existing organization permissions on retrieved context and tools.
4. Label source facts, inferred mappings, confidence and unresolved alternatives.
5. Present proposed changes as a reviewable draft.
6. Run the same validation as manual input.
7. Require explicit user confirmation and normal authorization before writes.
8. Record action and outcome where an authorized mutation occurs.

If the provider is unavailable, local deterministic help and core roster operations should remain usable where implemented.

## 10. Notifications and background work

- Ask for notification permission only when the user enables a notification feature.
- Explain whether a notification is local or server-push and what data it contains.
- Respect per-user and per-organization preferences and tenant boundaries.
- Retry transient delivery errors safely; expired subscriptions must be marked distinctly from temporary failures.
- A queued notification is not a delivered notification.

## 11. Accessibility, localization and responsive behavior

Every primary journey must be usable with keyboard navigation and assistive technologies, with readable validation messages, non-color-only status cues, Thai and English text that preserves meaning, and responsive layouts for supported screen sizes. These are acceptance requirements; repository presence of localization or responsive widgets is not proof of complete accessibility or device acceptance.

## 12. Journey acceptance evidence

For each journey, record:
- requirement ID and scenario;
- user/role and tenant context;
- source fixture or provider environment;
- expected state transitions and data invariants;
- automated test names and exact commit SHA;
- manual/device/provider evidence where required;
- PASS, FAIL, PENDING, SKIPPED or UNKNOWN.

Do not convert SKIPPED or UNKNOWN into PASS. A capability remains partial until all required acceptance evidence for its declared scope is available.
