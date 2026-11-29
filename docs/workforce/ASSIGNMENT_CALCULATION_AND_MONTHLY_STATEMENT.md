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

This gate is a domain-level calculation safeguard. It does not by itself
complete the production API adapter, statement persistence, authorization,
or monthly statement UI; those remain separate acceptance items.
