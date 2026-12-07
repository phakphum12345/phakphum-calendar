# Organization Member Management

This document describes the current organization membership and administration API. The route implementation and authorization checks in `backend/routes/api.php` and `backend/app/Http/Controllers/Api/V1/OrganizationController.php` are authoritative.

## Authorization

- Only organization owners and admins accepted by the existing `requireManager` policy may add members, change member roles, or remove members.
- The owner role is reserved. It cannot be assigned through member creation, changed through the role endpoint, or removed through the removal endpoint.
- Organization members must have an active membership to access organization member data.
- A removed member loses access immediately because membership authorization checks require `status = active`.

## Roles

The member role endpoint accepts:

- `staff`
- `incharge`
- `manager`
- `admin`

The owner role is intentionally excluded from the assignable role list.

## Endpoints

All endpoints are under `/api/v1` and require an authenticated Google account.

### List active members

`GET /organizations/{organizationId}/members`

Returns active memberships only.

### Add or reactivate a member

`POST /organizations/{organizationId}/members`

Request body:

```json
{
  "email": "member@example.com",
  "employee_id": "EMP-001",
  "role": "staff"
}
```

- `201` means a new membership was created.
- `200` means an existing inactive membership was reactivated.
- `409` means the account or employee identity conflicts with an active or existing assignment.

Reactivation updates the existing membership row rather than creating a duplicate.

### Change a member role

`PATCH /organizations/{organizationId}/members/{userId}`

Request body:

```json
{
  "role": "manager"
}
```

- `200` means the active member role was updated.
- `404` means no active membership exists for that user.
- `409` means the target is the protected owner membership.
- `422` means the requested role is not assignable.

### Remove a member

`DELETE /organizations/{organizationId}/members/{userId}`

Removal is a soft status change to `inactive`. It does not delete the membership row, user account, roster assignments, or historical data.

- `200` means the membership was deactivated.
- `404` means no active membership exists for that user.
- `409` means the target is the protected owner membership.

An administrator can later reactivate the same membership through the add-member endpoint.

## Join-request history

An already approved join-request record is retained as history. If its member is later removed, submitting a new request does not overwrite the approved record; the API returns `membership_inactive` and instructs the user to contact an administrator for reactivation.

If an older pending request is approved while an inactive membership row already exists, approval reactivates that row instead of inserting a duplicate.

## Audit and ownership limitations

- Membership lifecycle changes write append-only records to `organization_membership_audit_events`. The owner/admin-only endpoint `GET /organizations/{organizationId}/membership-audit` returns actor, subject, action, before/after state, and timestamp. Results are ordered by descending event ID and support `limit` (1–100) and `before_id` pagination.
- The audit log does not implement ownership transfer. Ownership transfer is not implemented; the owner membership is protected from role changes and removal.
- These endpoints do not modify production data by themselves; they act only when an authorized user invokes them.

## Verification

The implementation is covered by Laravel feature tests for authorization, role changes, owner protection, soft removal, access revocation, reactivation, preservation of approved join-request history, and membership audit lifecycle events / role restrictions, plus Flutter gateway and widget tests for the admin controls.
