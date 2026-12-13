<?php

namespace App\Http\Controllers\Api\V1;

use App\Services\ShiftPay\ShiftPayCalculationService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ShiftPayCalculationController
{
    public function __construct(private readonly ShiftPayCalculationService $calculator)
    {
        // Keep dependency construction explicit for Laravel's container.
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'date' => ['required', 'date_format:Y-m-d'],
            'employment_type' => ['required', Rule::in(['salaried', 'dailyPaid'])],
            'shift_type_id' => ['required', 'string', 'max:128'],
            'hours' => ['required', 'numeric', 'min:0', 'max:168'],
            'department' => ['nullable', 'string', 'max:120'],
            'location' => ['nullable', 'string', 'max:120'],
            'work_point' => ['nullable', 'string', 'max:120'],
            'assignment_purpose' => ['sometimes', Rule::in(['regularCoverage', 'breakRelief', 'premiumDuty', 'replacement', 'other'])],
            'work_confirmation_id' => ['sometimes', 'uuid'],
            'selected_source' => ['nullable', Rule::in(['personal', 'organization'])],
            'date_overrides' => ['sometimes', 'array', 'max:366'],
            'date_overrides.*' => [Rule::in(['regularWeekday', 'officialHoliday', 'weeklyDayOff', 'festival'])],
            'weekly_days_off' => ['sometimes', 'array', 'max:7'],
            'weekly_days_off.*' => ['integer', 'between:1,7'],
        ]);
        $this->assertDateOverrides($validated['date_overrides'] ?? []);

        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {
            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }

        $userId = $request->user()->id;

        return DB::transaction(function () use ($validated, $idempotencyKey, $userId): JsonResponse {
            // Match profile updates and membership revocation lock order, then keep
            // authorization and the immutable calculation snapshot in one transaction.
            DB::table('users')->where('id', $userId)->sharedLock()->first();
            $profile = DB::table('user_shift_pay_profiles')->where('user_id', $userId)->sharedLock()->first();
            $mode = $profile->mode ?? 'personal';
            $organizationId = $profile->organization_id ?? null;
            if (in_array($mode, ['organization', 'hybrid'], true) && $organizationId === null) {
                return response()->json(['error' => [
                    'code' => 'organization_required',
                    'message' => 'The selected Shift Pay mode requires an organization.',
                ]], 422);
            }

            $organizationProfile = null;
            if ($organizationId !== null) {
                DB::table('organizations')->where('id', $organizationId)->sharedLock()->first();
                $membership = DB::table('organization_memberships')
                    ->where('organization_id', $organizationId)
                    ->where('user_id', $userId)
                    ->where('status', 'active')->sharedLock()->first();
                abort_unless($membership !== null, 403, 'Active organization membership is required.');
                $organizationProfile = DB::table('organization_shift_pay_profiles')
                    ->where('organization_id', $organizationId)->sharedLock()->first();
            }

            $assignmentIdentity = null;
            $workConfirmation = null;
            if (isset($validated['work_confirmation_id'])) {
                if ($organizationId === null) {
                    return response()->json(['error' => [
                        'code' => 'organization_required',
                        'message' => 'Assignment-bound calculations require an organization-scoped approved work confirmation.',
                    ]], 422);
                }
                $workConfirmation = DB::table('shift_work_confirmations')
                    ->where('id', $validated['work_confirmation_id'])
                    ->where('organization_id', $organizationId)
                    ->sharedLock()
                    ->first();
                abort_unless($workConfirmation !== null, 404, 'Approved work confirmation not found.');
                abort_unless(
                    (string) $workConfirmation->submitted_by_user_id === (string) $userId,
                    403,
                    'Only the submitting employee can bind this calculation snapshot.',
                );
                abort_unless(
                    $workConfirmation->status === 'approved' &&
                    $workConfirmation->reviewed_by_user_id !== null &&
                    (string) $workConfirmation->reviewed_by_user_id !== (string) $workConfirmation->submitted_by_user_id &&
                    $workConfirmation->reviewed_at !== null,
                    422,
                    'An independently reviewed, approved work confirmation is required.',
                );
                if ($workConfirmation->roster_date !== $validated['date'] ||
                    $workConfirmation->shift_type_id !== $validated['shift_type_id'] ||
                    $workConfirmation->location !== ($validated['location'] ?? null)) {
                    return response()->json(['error' => [
                        'code' => 'assignment_calculation_mismatch',
                        'message' => 'Calculation date, shift type and location must match the approved assignment.',
                    ]], 409);
                }
                $scheduleLink = DB::table('organization_schedule_links')
                    ->where('organization_id', $organizationId)
                    ->where('schedule_id', $workConfirmation->schedule_id)
                    ->where('schedule_owner_user_id', $workConfirmation->schedule_owner_user_id)
                    ->sharedLock()
                    ->first();
                $scheduleRecord = DB::table('schedule_records')
                    ->where('owner_user_id', $workConfirmation->schedule_owner_user_id)
                    ->where('schedule_id', $workConfirmation->schedule_id)
                    ->where('state', 'live')
                    ->sharedLock()
                    ->first();
                $identityIsCurrent = $scheduleLink !== null && $scheduleRecord !== null &&
                    (int) $scheduleLink->schedule_generation === (int) $workConfirmation->schedule_generation &&
                    (int) $scheduleRecord->generation === (int) $workConfirmation->schedule_generation &&
                    hash_equals((string) $scheduleLink->schedule_fingerprint, (string) $workConfirmation->schedule_fingerprint) &&
                    hash_equals((string) $scheduleRecord->fingerprint, (string) $workConfirmation->schedule_fingerprint) &&
                    preg_match('/^[a-f0-9]{64}$/', (string) $workConfirmation->assignment_id) === 1;
                if ($identityIsCurrent === false) {
                    return response()->json(['error' => [
                        'code' => 'assignment_evidence_stale',
                        'message' => 'The approved assignment no longer matches the current linked Schedule generation and fingerprint.',
                    ]], 409);
                }
                $assignmentIdentity = [
                    'work_confirmation_id' => $workConfirmation->id,
                    'assignment_id' => $workConfirmation->assignment_id,
                    'schedule_id' => $workConfirmation->schedule_id,
                    'schedule_generation' => (int) $workConfirmation->schedule_generation,
                    'schedule_fingerprint' => $workConfirmation->schedule_fingerprint,
                    'employee_id' => $workConfirmation->employee_id,
                    'roster_date' => $workConfirmation->roster_date,
                ];
            }

            $validated['weekly_days_off'] ??= $this->decodeArray($organizationProfile?->weekly_days_off ?? null);
            $validated['date_overrides'] ??= $this->decodeArray($organizationProfile?->date_overrides ?? null);

            $rules = [
                'mode' => $mode,
                'hybrid_priority' => $profile->hybrid_priority ?? 'requireSelection',
                'currency_code' => $profile->currency_code ?? 'THB',
                'decimal_places' => (int) ($profile->decimal_places ?? 2),
                'version' => (int) ($profile->version ?? 0),
                'organization_version' => (int) ($organizationProfile->version ?? 0),
                'organization_currency_code' => $organizationProfile->currency_code ?? ($profile->currency_code ?? 'THB'),
                'organization_decimal_places' => (int) ($organizationProfile->decimal_places ?? $profile->decimal_places ?? 2),
            ];
            $personalRules = $profile?->personal_rules
                ? json_decode($profile->personal_rules, true, 512, JSON_THROW_ON_ERROR) : [];
            $organizationRules = $organizationProfile?->rules
                ? json_decode($organizationProfile->rules, true, 512, JSON_THROW_ON_ERROR) : [];
            $calculation = $this->calculator->calculate($validated, $personalRules, $organizationRules, $rules);
            $result = $calculation['result'];
            $requestHash = hash('sha256', json_encode([
                'input' => $validated,
                'mode' => $mode,
                'organization_id' => $organizationId,
                'profile_version' => $rules['version'],
                'organization_version' => $rules['organization_version'],
                'assignment_identity' => $assignmentIdentity,
            ], JSON_THROW_ON_ERROR));

            $existing = DB::table('shift_pay_calculation_snapshots')
                ->where('user_id', $userId)->where('idempotency_key', $idempotencyKey)->first();
            if ($existing !== null) {
                if (hash_equals($existing->request_hash, $requestHash) === false) {
                    throw new ConflictHttpException('Idempotency key was already used for a different calculation request.');
                }

                return response()->json(['data' => $this->snapshotResponse($existing)]);
            }

            $snapshotId = (string) Str::uuid();
            $now = now();
            try {
                DB::table('shift_pay_calculation_snapshots')->insert([
                    'id' => $snapshotId,
                    'user_id' => $userId,
                    'organization_id' => $organizationId,
                    'work_confirmation_id' => $assignmentIdentity['work_confirmation_id'] ?? null,
                    'assignment_id' => $assignmentIdentity['assignment_id'] ?? null,
                    'schedule_id' => $assignmentIdentity['schedule_id'] ?? null,
                    'schedule_generation' => $assignmentIdentity['schedule_generation'] ?? null,
                    'schedule_fingerprint' => $assignmentIdentity['schedule_fingerprint'] ?? null,
                    'employee_id' => $assignmentIdentity['employee_id'] ?? null,
                    'roster_date' => $assignmentIdentity['roster_date'] ?? null,
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'mode' => $mode,
                    'source' => $result['source'],
                    'engine_version' => '1.0.0',
                    'personal_profile_version' => $rules['version'],
                    'organization_profile_version' => $rules['organization_version'],
                    'input_snapshot' => json_encode($validated, JSON_THROW_ON_ERROR),
                    'rule_snapshot' => $calculation['selected_rule'] === null
                        ? null : json_encode($calculation['selected_rule'], JSON_THROW_ON_ERROR),
                    'result_snapshot' => json_encode($result, JSON_THROW_ON_ERROR),
                    'calculated_at' => $now,
                ]);
            } catch (QueryException $exception) {
                $existing = DB::table('shift_pay_calculation_snapshots')
                    ->where('user_id', $userId)->where('idempotency_key', $idempotencyKey)->first();
                if ($existing !== null && hash_equals($existing->request_hash, $requestHash)) {
                    return response()->json(['data' => $this->snapshotResponse($existing)]);
                }
                throw $exception;
            }

            $snapshot = DB::table('shift_pay_calculation_snapshots')->where('id', $snapshotId)->first();

            return response()->json(['data' => $this->snapshotResponse($snapshot)], 201);
        });
    }

    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $page = DB::table('shift_pay_calculation_snapshots')
            ->where('user_id', $request->user()->id)
            ->orderByDesc('calculated_at')
            ->orderByDesc('id')
            ->cursorPaginate((int) ($validated['limit'] ?? 50));

        return response()->json([
            'data' => array_map(fn (object $snapshot): array => $this->snapshotResponse($snapshot), $page->items()),
            'next_cursor' => $page->nextCursor()?->encode(),
        ]);
    }

    public function show(Request $request, string $snapshotId): JsonResponse
    {
        $snapshot = DB::table('shift_pay_calculation_snapshots')
            ->where('id', $snapshotId)
            ->where('user_id', $request->user()->id)
            ->first();
        abort_unless($snapshot !== null, 404, 'Shift Pay snapshot not found.');

        return response()->json(['data' => $this->snapshotResponse($snapshot)]);
    }

    /**
     * Appends an auditable link from an immutable calculation to its corrected replacement.
     * Both snapshots remain unchanged; the replacement must be a later snapshot owned by the same user.
     */
    public function createCorrection(Request $request, string $snapshotId): JsonResponse
    {
        $validated = $request->validate([
            'replacement_snapshot_id' => ['required', 'uuid'],
            'reason' => ['required', 'string', 'max:2000'],
        ]);
        $reason = trim($validated['reason']);
        if ($reason === '') {
            return response()->json(['error' => [
                'code' => 'correction_reason_required',
                'message' => 'A non-empty correction reason is required.',
            ]], 422);
        }
        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {
            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }

        $userId = $request->user()->id;
        $replacementId = $validated['replacement_snapshot_id'];
        if ($snapshotId === $replacementId) {
            return response()->json(['error' => [
                'code' => 'invalid_correction_replacement',
                'message' => 'A calculation snapshot cannot replace itself.',
            ]], 422);
        }
        $requestHash = hash('sha256', json_encode([
            'original_snapshot_id' => $snapshotId,
            'replacement_snapshot_id' => $replacementId,
            'reason' => $reason,
        ], JSON_THROW_ON_ERROR));

        $correction = DB::transaction(function () use (
            $userId,
            $snapshotId,
            $replacementId,
            $idempotencyKey,
            $requestHash,
            $reason,
        ): object {
            $existing = DB::table('shift_pay_calculation_corrections')
                ->where('user_id', $userId)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null) {
                if (hash_equals($existing->request_hash, $requestHash) === false) {
                    throw new ConflictHttpException('Idempotency key was already used for a different correction.');
                }

                return $existing;
            }

            $original = DB::table('shift_pay_calculation_snapshots')
                ->where('id', $snapshotId)->where('user_id', $userId)->lockForUpdate()->first();
            $replacement = DB::table('shift_pay_calculation_snapshots')
                ->where('id', $replacementId)->where('user_id', $userId)->lockForUpdate()->first();
            abort_unless($original !== null && $replacement !== null, 404, 'Both calculation snapshots must belong to the authenticated user.');

            $originalInput = json_decode($original->input_snapshot, true, 512, JSON_THROW_ON_ERROR);
            $replacementInput = json_decode($replacement->input_snapshot, true, 512, JSON_THROW_ON_ERROR);
            $sameCalculationContext = true;
            foreach (['date', 'employment_type', 'shift_type_id', 'department', 'location', 'work_point', 'assignment_purpose'] as $field) {
                if (($originalInput[$field] ?? null) !== ($replacementInput[$field] ?? null)) {
                    $sameCalculationContext = false;
                    break;
                }
            }

            if ($original->organization_id !== $replacement->organization_id ||
                $original->work_confirmation_id !== $replacement->work_confirmation_id ||
                $original->assignment_id !== $replacement->assignment_id ||
                $original->schedule_id !== $replacement->schedule_id ||
                $original->schedule_generation !== $replacement->schedule_generation ||
                $original->schedule_fingerprint !== $replacement->schedule_fingerprint ||
                $original->employee_id !== $replacement->employee_id ||
                $original->roster_date !== $replacement->roster_date ||
                $sameCalculationContext === false ||
                strcmp((string) $replacement->calculated_at, (string) $original->calculated_at) <= 0) {
                abort(409, 'The replacement must be a later calculation for the same organization, date, and assignment context.');
            }

            if (DB::table('shift_pay_calculation_corrections')->where('original_snapshot_id', $snapshotId)->exists()) {
                abort(409, 'This calculation snapshot already has a correction successor.');
            }
            if (DB::table('shift_pay_calculation_corrections')->where('replacement_snapshot_id', $replacementId)->exists()) {
                abort(409, 'The replacement snapshot is already linked to another correction.');
            }

            $id = (string) Str::uuid();
            $now = now();
            DB::table('shift_pay_calculation_corrections')->insert([
                'id' => $id,
                'user_id' => $userId,
                'original_snapshot_id' => $snapshotId,
                'replacement_snapshot_id' => $replacementId,
                'idempotency_key' => $idempotencyKey,
                'request_hash' => $requestHash,
                'reason' => $reason,
                'created_at' => $now,
            ]);

            return DB::table('shift_pay_calculation_corrections')->where('id', $id)->first();
        });

        return response()->json(['data' => $this->correctionResponse($correction)], 201);
    }

    /** Lists direct immutable correction links touching the requested snapshot. */
    public function corrections(Request $request, string $snapshotId): JsonResponse
    {
        $validated = $request->validate([
            'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $snapshot = DB::table('shift_pay_calculation_snapshots')
            ->where('id', $snapshotId)->where('user_id', $request->user()->id)->first();
        abort_unless($snapshot !== null, 404, 'Shift Pay snapshot not found.');

        $rows = DB::table('shift_pay_calculation_corrections')
            ->where('user_id', $request->user()->id)
            ->where(function ($query) use ($snapshotId): void {
                $query->where('original_snapshot_id', $snapshotId)
                    ->orWhere('replacement_snapshot_id', $snapshotId);
            })
            ->orderBy('created_at')
            ->limit((int) ($validated['limit'] ?? 50))
            ->get();

        return response()->json([
            'data' => $rows->map(fn (object $row): array => $this->correctionResponse($row))->all(),
        ]);
    }

    private function correctionResponse(object $correction): array
    {
        $original = DB::table('shift_pay_calculation_snapshots')
            ->where('id', $correction->original_snapshot_id)
            ->where('user_id', $correction->user_id)->first();
        $replacement = DB::table('shift_pay_calculation_snapshots')
            ->where('id', $correction->replacement_snapshot_id)
            ->where('user_id', $correction->user_id)->first();

        return [
            'id' => $correction->id,
            'original_snapshot_id' => $correction->original_snapshot_id,
            'replacement_snapshot_id' => $correction->replacement_snapshot_id,
            'reason' => $correction->reason,
            'created_at' => $correction->created_at,
            'original' => $original === null ? null : $this->snapshotResponse($original),
            'replacement' => $replacement === null ? null : $this->snapshotResponse($replacement),
        ];
    }

    private function assertDateOverrides(array $overrides): void
    {
        foreach ($overrides as $date => $category) {
            if (preg_match('/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/', (string) $date) !== 1) {
                abort(422, 'Date override keys must use YYYY-MM-DD.');
            }
            [$year, $month, $day] = array_map('intval', explode('-', (string) $date));
            if (checkdate($month, $day, $year) === false) {
                abort(422, 'Date override keys must be valid calendar dates.');
            }
            if (in_array($category, ['regularWeekday', 'officialHoliday', 'weeklyDayOff', 'festival'], true) === false) {
                abort(422, 'Date override categories must be supported workday categories.');
            }
        }
    }

    private function decodeArray(?string $json): array
    {
        return $json === null ? [] : json_decode($json, true, 512, JSON_THROW_ON_ERROR);
    }

    private function snapshotResponse(object $snapshot): array
    {
        return [
            'id' => $snapshot->id,
            'mode' => $snapshot->mode,
            'source' => $snapshot->source,
            'engine_version' => $snapshot->engine_version,
            'personal_profile_version' => (int) $snapshot->personal_profile_version,
            'organization_profile_version' => (int) $snapshot->organization_profile_version,
            'input' => json_decode($snapshot->input_snapshot, true, 512, JSON_THROW_ON_ERROR),
            'rule' => $snapshot->rule_snapshot === null
                ? null : json_decode($snapshot->rule_snapshot, true, 512, JSON_THROW_ON_ERROR),
            'result' => json_decode($snapshot->result_snapshot, true, 512, JSON_THROW_ON_ERROR),
            'calculated_at' => $snapshot->calculated_at,
            'assignment' => $snapshot->work_confirmation_id === null ? null : [
                'work_confirmation_id' => $snapshot->work_confirmation_id,
                'assignment_id' => $snapshot->assignment_id,
                'schedule_id' => $snapshot->schedule_id,
                'schedule_generation' => (int) $snapshot->schedule_generation,
                'schedule_fingerprint' => $snapshot->schedule_fingerprint,
                'employee_id' => $snapshot->employee_id,
                'roster_date' => $snapshot->roster_date,
            ],
        ];
    }
}
