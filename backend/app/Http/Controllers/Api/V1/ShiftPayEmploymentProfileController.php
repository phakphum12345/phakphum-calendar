<?php

namespace App\Http\Controllers\Api\V1;

use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ShiftPayEmploymentProfileController
{
    private const COMPENSATION_BASES = [
        'monthly_salary',
        'hourly',
        'daily',
        'per_shift',
        'per_task',
    ];

    private const PAYMENT_FREQUENCIES = [
        'weekly',
        'biweekly',
        'twice_monthly',
        'monthly',
        'per_milestone',
        'custom',
    ];

    public function index(Request $request): JsonResponse
    {
        return DB::transaction(function () use ($request): JsonResponse {
            $validated = $request->validate([
                'organization_id' => ['sometimes', 'uuid', 'exists:organizations,id'],
                'employee_id' => ['sometimes', 'string', 'max:128'],
                'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
            ]);

            if (isset($validated['organization_id'])) {
                $this->lockOrganizationForRead($validated['organization_id'], $request->user()->id);
            }

            $query = DB::table('employee_compensation_profiles');
            if (isset($validated['organization_id'])) {
                $this->requireManager($request, $validated['organization_id']);
                $query->where('organization_id', $validated['organization_id']);
            } else {
                $query->whereNull('organization_id')
                    ->where('owner_user_id', $request->user()->id);
            }

            if (isset($validated['employee_id'])) {
                $query->where('employee_id', $validated['employee_id']);
            }

            $profiles = $query->orderBy('employee_id')
                ->orderByDesc('effective_from')
                ->orderByDesc('version')
                ->limit((int) ($validated['limit'] ?? 100))
                ->get();

            return response()->json([
                'data' => $profiles->map(fn (object $profile): array => $this->profileResponse($profile))->all(),
            ]);

        });
    }

    public function effective(Request $request): JsonResponse
    {
        return DB::transaction(function () use ($request): JsonResponse {
            $validated = $request->validate([
                'organization_id' => ['sometimes', 'uuid', 'exists:organizations,id'],
                'employee_id' => ['required', 'string', 'max:128'],
                'date' => ['required', 'date_format:Y-m-d'],
            ]);

            if (isset($validated['organization_id'])) {
                $this->lockOrganizationForRead($validated['organization_id'], $request->user()->id);
            }

            $query = DB::table('employee_compensation_profiles')
                ->where('employee_id', $validated['employee_id'])
                ->whereDate('effective_from', '<=', $validated['date'])
                ->where(function ($builder) use ($validated): void {
                    $builder->whereNull('effective_to')
                        ->orWhereDate('effective_to', '>=', $validated['date']);
                });

            if (isset($validated['organization_id'])) {
                $this->requireManager($request, $validated['organization_id']);
                $query->where('organization_id', $validated['organization_id']);
            } else {
                $query->whereNull('organization_id')
                    ->where('owner_user_id', $request->user()->id);
            }

            $profile = $query
                ->orderByDesc('effective_from')
                ->orderByDesc('version')
                ->orderByDesc('created_at')
                ->first();

            return response()->json([
                'data' => $profile === null ? null : $this->profileResponse($profile),
            ]);

        });
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'organization_id' => ['nullable', 'uuid', 'exists:organizations,id'],
            'employee_id' => ['required', 'string', 'max:128'],
            'pay_name' => ['nullable', 'string', 'max:128', 'regex:/\\S/'],
            'employment_relationship' => ['required', 'string', 'min:1', 'max:64', 'regex:/\S/'],
            'employment_term' => ['required', 'string', 'min:1', 'max:64', 'regex:/\S/'],
            'compensation_basis' => ['required', Rule::in(self::COMPENSATION_BASES)],
            'shift_pay_rule_classification' => ['sometimes', Rule::in(['salaried', 'dailyPaid'])],
            'payment_frequency' => ['required', Rule::in(self::PAYMENT_FREQUENCIES)],
            'currency_code' => ['sometimes', 'regex:/^[A-Z]{3}$/'],
            'base_amount' => ['required', 'numeric', 'decimal:0,4', 'gt:0', 'max:9999999999.9999'],
            'effective_from' => ['required', 'date_format:Y-m-d'],
            'effective_to' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:effective_from'],
        ]);

        $actorId = $request->user()->id;
        $organizationId = $validated['organization_id'] ?? null;
        if ($organizationId !== null) {
            $this->requireManager($request, $organizationId);
        }

        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {
            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }

        $ruleClassification = $validated['shift_pay_rule_classification'] ?? (
            $validated['compensation_basis'] === 'monthly_salary' ? 'salaried' : 'dailyPaid'
        );
        $requestHash = hash('sha256', json_encode($validated + [
            'shift_pay_rule_classification' => $ruleClassification,
        ], JSON_THROW_ON_ERROR));
        $existing = DB::transaction(function () use ($organizationId, $actorId, $idempotencyKey): ?object {
            if ($organizationId !== null) {
                DB::table('organizations')->where('id', $organizationId)->sharedLock()->first();
                $membership = DB::table('organization_memberships')
                    ->where('organization_id', $organizationId)
                    ->where('user_id', $actorId)
                    ->where('status', 'active')
                    ->sharedLock()
                    ->first();
                abort_unless(
                    $membership !== null && in_array($membership->role, ['owner', 'admin'], true),
                    403,
                    'Organization owner or admin role is required to manage compensation terms.',
                );
            } else {
                DB::table('users')->where('id', $actorId)->sharedLock()->first();
            }

            return DB::table('employee_compensation_profiles')
                ->where('created_by_user_id', $actorId)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
        });
        if ($existing !== null) {
            if (! hash_equals($existing->request_hash, $requestHash)) {
                throw new ConflictHttpException('Idempotency key was already used for a different compensation profile.');
            }

            return response()->json(['data' => $this->profileResponse($existing)]);
        }

        $scopeKey = hash('sha256', $organizationId === null
            ? 'personal:'.$actorId
            : 'organization:'.$organizationId);
        $profileId = (string) Str::uuid();
        $now = now();

        try {
            DB::transaction(function () use (
                $actorId,
                $organizationId,
                $validated,
                $ruleClassification,
                $idempotencyKey,
                $requestHash,
                $scopeKey,
                $profileId,
                $now,
            ): void {
                if ($organizationId !== null) {
                    DB::table('organizations')
                        ->where('id', $organizationId)
                        ->lockForUpdate()
                        ->first();

                    $membership = DB::table('organization_memberships')
                        ->where('organization_id', $organizationId)
                        ->where('user_id', $actorId)
                        ->where('status', 'active')
                        ->lockForUpdate()
                        ->first();
                    abort_unless(
                        $membership !== null && in_array($membership->role, ['owner', 'admin'], true),
                        403,
                        'Organization owner or admin role is required to manage compensation terms.',
                    );
                    abort_unless(
                        DB::table('organization_memberships')
                            ->where('organization_id', $organizationId)
                            ->where('employee_id', $validated['employee_id'])
                            ->where('status', 'active')
                            ->exists(),
                        422,
                        'The employee must be an active member of this organization.',
                    );
                } else {
                    DB::table('users')->where('id', $actorId)->lockForUpdate()->first();
                }

                $latest = DB::table('employee_compensation_profiles')
                    ->where('scope_key', $scopeKey)
                    ->where('employee_id', $validated['employee_id'])
                    ->orderByDesc('version')
                    ->lockForUpdate()
                    ->first();

                DB::table('employee_compensation_profiles')->insert([
                    'id' => $profileId,
                    'created_by_user_id' => $actorId,
                    'owner_user_id' => $organizationId === null ? $actorId : null,
                    'organization_id' => $organizationId,
                    'employee_id' => $validated['employee_id'],
                    'pay_name' => isset($validated['pay_name']) ? trim($validated['pay_name']) : null,
                    'scope_key' => $scopeKey,
                    'employment_relationship' => trim($validated['employment_relationship']),
                    'employment_term' => trim($validated['employment_term']),
                    'compensation_basis' => $validated['compensation_basis'],
                    'shift_pay_rule_classification' => $ruleClassification,
                    'payment_frequency' => $validated['payment_frequency'],
                    'currency_code' => $validated['currency_code'] ?? 'THB',
                    'base_amount' => $validated['base_amount'],
                    'effective_from' => $validated['effective_from'],
                    'effective_to' => $validated['effective_to'] ?? null,
                    'version' => ((int) ($latest->version ?? 0)) + 1,
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::transaction(function () use ($organizationId, $actorId, $idempotencyKey): ?object {
                if ($organizationId !== null) {
                    DB::table('organizations')->where('id', $organizationId)->sharedLock()->first();
                    $membership = DB::table('organization_memberships')
                        ->where('organization_id', $organizationId)
                        ->where('user_id', $actorId)
                        ->where('status', 'active')
                        ->sharedLock()
                        ->first();
                    abort_unless(
                        $membership !== null && in_array($membership->role, ['owner', 'admin'], true),
                        403,
                        'Organization owner or admin role is required to manage compensation terms.',
                    );
                } else {
                    DB::table('users')->where('id', $actorId)->sharedLock()->first();
                }

                return DB::table('employee_compensation_profiles')
                    ->where('created_by_user_id', $actorId)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
            });
            if ($existing !== null && hash_equals($existing->request_hash, $requestHash)) {
                return response()->json(['data' => $this->profileResponse($existing)]);
            }
            throw $exception;
        }

        $profile = DB::table('employee_compensation_profiles')->where('id', $profileId)->first();

        return response()->json(['data' => $this->profileResponse($profile)], 201);
    }

    public function show(Request $request, string $profileId): JsonResponse
    {
        return DB::transaction(function () use ($request, $profileId): JsonResponse {
            $profile = DB::table('employee_compensation_profiles')->where('id', $profileId)->first();
            abort_unless($profile !== null, 404, 'Compensation profile not found.');

            if ($profile->organization_id !== null) {
                $this->lockOrganizationForRead($profile->organization_id, $request->user()->id);
                $this->requireManager($request, $profile->organization_id);
            } else {
                abort_unless((string) $profile->owner_user_id === (string) $request->user()->id, 404);
            }

            return response()->json(['data' => $this->profileResponse($profile)]);

        });
    }

    private function lockOrganizationForRead(string $organizationId, int|string $userId): void
    {
        DB::table('organizations')->where('id', $organizationId)->sharedLock()->first();
        $membership = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $userId)
            ->where('status', 'active')
            ->sharedLock()
            ->first();

        abort_unless(
            $membership !== null && in_array($membership->role, ['owner', 'admin'], true),
            403,
            'Organization owner or admin role is required to access compensation terms.',
        );
    }

    private function requireManager(Request $request, string $organizationId): object
    {
        $membership = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $request->user()->id)
            ->where('status', 'active')
            ->first();

        abort_unless(
            $membership !== null && in_array($membership->role, ['owner', 'admin'], true),
            403,
            'Organization owner or admin role is required to access compensation terms.',
        );

        return $membership;
    }

    private function profileResponse(object $profile): array
    {
        return [
            'id' => $profile->id,
            'organization_id' => $profile->organization_id,
            'employee_id' => $profile->employee_id,
            'pay_name' => $profile->pay_name ?? null,
            'employment_relationship' => $profile->employment_relationship,
            'employment_term' => $profile->employment_term,
            'compensation_basis' => $profile->compensation_basis,
            'shift_pay_rule_classification' => $profile->shift_pay_rule_classification,
            'payment_frequency' => $profile->payment_frequency,
            'currency_code' => $profile->currency_code,
            'base_amount' => (string) $profile->base_amount,
            'effective_from' => $profile->effective_from,
            'effective_to' => $profile->effective_to,
            'version' => (int) $profile->version,
            'created_at' => $profile->created_at,
        ];
    }
}
