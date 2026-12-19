<?php

namespace App\Http\Controllers\Api\V1;

use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class OrganizationDepartmentController
{
    public function index(Request $request, string $organizationId): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId): JsonResponse {
            $this->lockMembership($request->user()->id, $organizationId, false);

            $departments = DB::table('organization_departments')
                ->where('organization_id', $organizationId)
                ->where('is_active', true)
                ->orderBy('name')
                ->orderBy('code')
                ->get([
                    'id',
                    'organization_id',
                    'code',
                    'name',
                    'is_active',
                    'created_at',
                    'updated_at',
                ])
                ->map(static fn (object $department): array => [
                    'id' => $department->id,
                    'organization_id' => $department->organization_id,
                    'code' => $department->code,
                    'name' => $department->name,
                    'is_active' => (bool) $department->is_active,
                    'created_at' => $department->created_at,
                    'updated_at' => $department->updated_at,
                ]);

            return response()->json(['data' => $departments]);
        });
    }

    public function store(Request $request, string $organizationId): JsonResponse
    {
        $validated = $request->validate([
            'code' => ['required', 'string', 'max:40'],
            'name' => ['required', 'string', 'max:120'],
        ]);
        $code = Str::upper(trim($validated['code']));
        $name = trim($validated['name']);
        if ($code === '' || $name === '') {
            return response()->json([
                'error' => [
                    'code' => 'invalid_department',
                    'message' => 'A department code and name are required.',
                ],
            ], 422);
        }

        try {
            $department = DB::transaction(function () use (
                $request,
                $organizationId,
                $code,
                $name,
            ): array {
                $this->lockManager($request->user()->id, $organizationId);
                $existing = DB::table('organization_departments')
                    ->where('organization_id', $organizationId)
                    ->where('code', $code)
                    ->lockForUpdate()
                    ->first();
                if ($existing !== null) {
                    return ['conflict' => true];
                }

                $id = (string) Str::uuid();
                $now = now();
                DB::table('organization_departments')->insert([
                    'id' => $id,
                    'organization_id' => $organizationId,
                    'code' => $code,
                    'name' => $name,
                    'is_active' => true,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                $this->recordDepartmentAudit(
                    $organizationId,
                    $id,
                    $request->user()->id,
                    'created',
                    null,
                    ['code' => $code, 'name' => $name, 'is_active' => true],
                );

                return [
                    'conflict' => false,
                    'data' => [
                        'id' => $id,
                        'organization_id' => $organizationId,
                        'code' => $code,
                        'name' => $name,
                        'is_active' => true,
                    ],
                ];
            });
        } catch (QueryException $exception) {
            if (! $this->isUniqueConstraintViolation($exception)) {
                throw $exception;
            }

            return $this->departmentConflict();
        }

        if ($department['conflict']) {
            return $this->departmentConflict();
        }

        return response()->json(['data' => $department['data']], 201);
    }

    public function update(
        Request $request,
        string $organizationId,
        string $departmentId,
    ): JsonResponse {
        $validated = $request->validate([
            'code' => ['sometimes', 'required', 'string', 'max:40'],
            'name' => ['sometimes', 'required', 'string', 'max:120'],
            'is_active' => ['sometimes', 'required', 'boolean'],
        ]);
        if ($validated === []) {
            return response()->json([
                'error' => [
                    'code' => 'empty_department_update',
                    'message' => 'At least one department field must be provided.',
                ],
            ], 422);
        }
        if (isset($validated['code'])) {
            $validated['code'] = Str::upper(trim($validated['code']));
        }
        if (isset($validated['name'])) {
            $validated['name'] = trim($validated['name']);
        }
        if (($validated['code'] ?? 'not-validated') === '' ||
            ($validated['name'] ?? 'not-validated') === '') {
            return response()->json([
                'error' => [
                    'code' => 'invalid_department',
                    'message' => 'Department code and name cannot be empty.',
                ],
            ], 422);
        }

        try {
            $result = DB::transaction(function () use (
                $request,
                $organizationId,
                $departmentId,
                $validated,
            ): array {
                $this->lockManager($request->user()->id, $organizationId);
                $department = DB::table('organization_departments')
                    ->where('organization_id', $organizationId)
                    ->where('id', $departmentId)
                    ->lockForUpdate()
                    ->first();
                if ($department === null) {
                    return ['not_found' => true];
                }

                $before = [
                    'code' => $department->code,
                    'name' => $department->name,
                    'is_active' => (bool) $department->is_active,
                ];
                $after = [
                    'code' => $validated['code'] ?? $department->code,
                    'name' => $validated['name'] ?? $department->name,
                    'is_active' => array_key_exists('is_active', $validated)
                        ? (bool) $validated['is_active']
                        : (bool) $department->is_active,
                ];
                if ($before === $after) {
                    return ['not_found' => false, 'data' => [
                        'id' => $departmentId,
                        'organization_id' => $organizationId,
                        ...$after,
                    ]];
                }

                DB::table('organization_departments')
                    ->where('id', $departmentId)
                    ->where('organization_id', $organizationId)
                    ->update([
                        ...$after,
                        'updated_at' => now(),
                    ]);
                $this->recordDepartmentAudit(
                    $organizationId,
                    $departmentId,
                    $request->user()->id,
                    'updated',
                    $before,
                    $after,
                );

                return ['not_found' => false, 'data' => [
                    'id' => $departmentId,
                    'organization_id' => $organizationId,
                    ...$after,
                ]];
            });
        } catch (QueryException $exception) {
            if (! $this->isUniqueConstraintViolation($exception)) {
                throw $exception;
            }

            return $this->departmentConflict();
        }

        if ($result['not_found']) {
            return response()->json([
                'error' => [
                    'code' => 'department_not_found',
                    'message' => 'The department was not found in this organization.',
                ],
            ], 404);
        }

        return response()->json(['data' => $result['data']]);
    }

    public function updateMemberDepartment(
        Request $request,
        string $organizationId,
        string $userId,
    ): JsonResponse {
        $validated = $request->validate([
            'department_id' => ['present', 'nullable', 'uuid'],
        ]);

        return DB::transaction(function () use (
            $request,
            $organizationId,
            $userId,
            $validated,
        ): JsonResponse {
            $this->lockManager($request->user()->id, $organizationId);
            $member = DB::table('organization_memberships')
                ->where('organization_id', $organizationId)
                ->where('user_id', $userId)
                ->where('status', 'active')
                ->lockForUpdate()
                ->first();
            if ($member === null) {
                return response()->json([
                    'error' => [
                        'code' => 'member_not_found',
                        'message' => 'The active organization member was not found.',
                    ],
                ], 404);
            }

            $departmentId = $validated['department_id'];
            $department = null;
            if ($departmentId !== null) {
                $department = DB::table('organization_departments')
                    ->where('id', $departmentId)
                    ->where('organization_id', $organizationId)
                    ->where('is_active', true)
                    ->lockForUpdate()
                    ->first();
                if ($department === null) {
                    return response()->json([
                        'error' => [
                            'code' => 'department_not_available',
                            'message' => 'Choose an active department in this organization, or null to clear it.',
                        ],
                    ], 422);
                }
            }

            if ($member->department_id !== $departmentId) {
                DB::table('organization_memberships')
                    ->where('id', $member->id)
                    ->update([
                        'department_id' => $departmentId,
                        'updated_at' => now(),
                    ]);
                DB::table('organization_membership_audit_events')->insert([
                    'organization_id' => $organizationId,
                    'actor_user_id' => $request->user()->id,
                    'subject_user_id' => $userId,
                    'action' => 'department_changed',
                    'before_state' => json_encode([
                        'employee_id' => $member->employee_id,
                        'department_id' => $member->department_id,
                    ], JSON_THROW_ON_ERROR),
                    'after_state' => json_encode([
                        'employee_id' => $member->employee_id,
                        'department_id' => $departmentId,
                    ], JSON_THROW_ON_ERROR),
                    'created_at' => now(),
                ]);
            }

            return response()->json([
                'data' => [
                    'user_id' => (string) $member->user_id,
                    'department_id' => $departmentId,
                    'department_code' => $department?->code,
                    'department_name' => $department?->name,
                ],
            ]);
        });
    }

    private function lockMembership(
        int|string $userId,
        string $organizationId,
        bool $forUpdate = true,
    ): object {
        $organizationQuery = DB::table('organizations')->where('id', $organizationId);
        if ($forUpdate) {
            $organizationQuery->lockForUpdate();
        } else {
            $organizationQuery->sharedLock();
        }
        $organizationQuery->first();

        $membershipQuery = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $userId)
            ->where('status', 'active');
        if ($forUpdate) {
            $membershipQuery->lockForUpdate();
        } else {
            $membershipQuery->sharedLock();
        }
        $membership = $membershipQuery->first();

        abort_unless($membership !== null, 403, 'Active organization membership is required.');

        return $membership;
    }

    private function lockManager(int|string $userId, string $organizationId): object
    {
        $membership = $this->lockMembership($userId, $organizationId);
        abort_unless(
            in_array($membership->role, ['owner', 'admin'], true),
            403,
            'Organization owner or admin role is required.',
        );

        return $membership;
    }

    private function recordDepartmentAudit(
        string $organizationId,
        string $departmentId,
        int|string $actorUserId,
        string $action,
        ?array $beforeState,
        ?array $afterState,
    ): void {
        DB::table('organization_department_audit_events')->insert([
            'id' => (string) Str::uuid(),
            'organization_id' => $organizationId,
            'department_id' => $departmentId,
            'actor_user_id' => $actorUserId,
            'action' => $action,
            'before_state' => $beforeState === null
                ? null
                : json_encode($beforeState, JSON_THROW_ON_ERROR),
            'after_state' => $afterState === null
                ? null
                : json_encode($afterState, JSON_THROW_ON_ERROR),
            'created_at' => now(),
        ]);
    }

    private function isUniqueConstraintViolation(QueryException $exception): bool
    {
        $message = strtolower($exception->getMessage());

        return str_contains($message, 'unique constraint') ||
            str_contains($message, 'duplicate entry') ||
            str_contains($message, 'unique violation');
    }

    private function departmentConflict(): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'department_conflict',
                'message' => 'A department with this code already exists in this organization.',
            ],
        ], 409);
    }
}
