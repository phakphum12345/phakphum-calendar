# Assignment calculation and monthly statement

Only confirmed assignments are eligible for actual statements. Draft, unreviewed import and forecast remain separate.

Persist assignment identity/scope/date/hours/shift/location, selected source, rule ID/version, formula inputs, rounding, currency, result state, amount, calculation version and timestamp. Reprocessing must not create duplicate payable rows.

Issued snapshots are immutable; corrections create auditable adjustment events. Monthly statements include period, mode, source policy, currency, assignment detail, treatment states, totals and reconciliation to eligible rows.

## Fulfillment evidence gate

The Flutter statement builder exposes `buildFromFulfillmentEvidence` and
accepts only explicit `ShiftPayFulfillmentEvidence` records. A record must
match the exact schedule, calendar date, employee, shift type and location;
the receiving employee must be the employee being paid; the transaction must
be `approved` or `completed`; Calendar sync must be `synced`; and
`fulfilled_at` must be present and no earlier than the scheduled shift end.
A Calendar event mapping by itself is never fulfillment evidence.

The transaction API already returns each transfer's `fulfilled_at` together
with its transaction status and sync status. The API response adapter must map
the transfer's stable roster assignment identity to the Schedule assignment
before constructing this evidence. Do not infer that identity from display
names, shift codes alone, or event IDs. If the mapping is unavailable or
ambiguous, omit the evidence and keep the assignment non-payable.

## Ordinary work confirmation evidence gate

For non-transfer assignments, the Flutter statement builder also exposes
`buildFromWorkConfirmationEvidence`. It accepts only approved organization
work-confirmation records with a distinct submitter and reviewer, exact
schedule/date/employee/shift/location identity, and submitted/reviewed UTC
timestamps no earlier than the server-derived `scheduled_end_at`. Evidence
must match the current schedule generation and SHA-256 fingerprint supplied
to the builder. Missing or stale revision evidence leaves the assignment
non-payable. Calendar sync is intentionally not required for an ordinary
worked shift.

The work-confirmation API persists the scheduled end in UTC after resolving
the roster's local time with the organization's configured IANA timezone. The
API response includes this end time, schedule generation and fingerprint so
the client evidence mapper can fail closed rather than infer them.

This gate is a domain-level calculation safeguard. The working branch now adds an
organization-scoped monthly statement API and Settings card. Managers can issue,
list, and read immutable statement snapshots, and create a reasoned correction
version without changing the prior snapshot. The server resolves effective-dated
employee compensation profiles and rechecks independent approval plus the live
Schedule generation/fingerprint before it issues a statement.

The first API version supports per-shift rates and a full-month monthly salary.
It deliberately rejects hourly/daily/task bases without corresponding approved
actual-work evidence, rejects mid-month salary proration, and blocks periods
containing approved/completed transferred shifts until recipient-side fulfillment
evidence is integrated. Per-shift-type rule resolution, transfer inclusion,
exports, production deployment, and live acceptance remain incomplete. See
[Monthly Statement API](MONTHLY_STATEMENT_API.md) for the exact contract and
remaining boundaries.
