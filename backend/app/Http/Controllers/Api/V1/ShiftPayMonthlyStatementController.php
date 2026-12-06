<?php

namespace App\Http\Controllers\Api\V1;

use App\Services\ShiftPay\ShiftPayAssignmentScheduleMatcher;
use App\Services\ShiftPay\ShiftPayCalculationService;
use App\Services\ShiftPay\ShiftPayFulfillmentScheduleMatcher;
use DateTimeImmutable;
use DateTimeZone;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ShiftPayMonthlyStatementController
{
    public function __construct(
        private readonly ShiftPayCalculationService $calculator,
        private readonly ShiftPayAssignmentScheduleMatcher $assignmentMatcher,
        private readonly ShiftPayFulfillmentScheduleMatcher $fulfillmentMatcher,
    ) {}

    /**
     * Returns only the authenticated employee's own issued statements.
     * Managers use the separate organization-wide statement endpoint.
     */
    public function mine(Request $request, string $organizationId): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId): JsonResponse {
            DB::table('organizations')->where('id', $organizationId)->sharedLock()->first();
            $membership = DB::table('organization_memberships')
                ->where('organization_id', $organizationId)
                ->where('user_id', $request->user()->id)
                ->where('status', 'active')
                ->sharedLock()
                ->first();
            abort_unless(
                $membership !== null && is_string($membership->employee_id) && trim($membership->employee_id) !== '',
                403,
                'An active employee membership is required to view personal statements.',
            );

            $validated = $request->validate([
                'period' => ['sometimes', 'regex:/^\\d{4}-\\d{2}$/'],
                'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
            ]);
            $query = DB::table('shift_pay_monthly_statements')
                ->where('organization_id', $organizationId)
                ->where('employee_id', $membership->employee_id);
            if (isset($validated['period'])) {
                [$year, $month] = array_map('intval', explode('-', $validated['period']));
                if (! checkdate($month, 1, $year)) {
                    return response()->json(['error' => [
                        'code' => 'invalid_statement_period',
                        'message' => 'The statement period must be a valid YYYY-MM month.',
                    ]], 422);
                }
                $query->whereDate('period_start', sprintf('%04d-%02d-01', $year, $month));
            }

            $rows = $query->orderByDesc('period_start')
                ->orderByDesc('version')
                ->limit((int) ($validated['limit'] ?? 50))
                ->get();

            return response()->json([
                'data' => $rows->map(fn (object $row): array => $this->statementResponse($row))->all(),
            ]);
        
        });
    }

    public function index(Request $request, string $organizationId): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId): JsonResponse {
            $this->requireManager($request, $organizationId);
            $validated = $request->validate([
                'employee_id' => ['sometimes', 'string', 'max:128'],
                'period' => ['sometimes', 'regex:/^\d{4}-\d{2}$/'],
                'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
            ]);
            $query = DB::table('shift_pay_monthly_statements')
                ->where('organization_id', $organizationId);
            if (isset($validated['employee_id'])) {
                $query->where('employee_id', $validated['employee_id']);
            }
            if (isset($validated['period'])) {
                [$year, $month] = array_map('intval', explode('-', $validated['period']));
                if (! checkdate($month, 1, $year)) {

                    return response()->json(['error' => [
                        'code' => 'invalid_statement_period',
                        'message' => 'The statement period must be a valid YYYY-MM month.',
                    ]], 422);
                }
                $query->whereDate('period_start', sprintf('%04d-%02d-01', $year, $month));
            }
            $rows = $query->orderByDesc('period_start')
                ->orderBy('employee_id')
                ->orderByDesc('version')
                ->limit((int) ($validated['limit'] ?? 50))
                ->get();

            return response()->json([
                'data' => $rows->map(fn (object $row): array => $this->statementResponse($row))->all(),
            ]);
        
        });
    }

    public function store(Request $request, string $organizationId): JsonResponse
    {
        $this->requireManager($request, $organizationId);
        $validated = $request->validate([
            'employee_id' => ['required', 'string', 'max:128'],
            'period' => ['required', 'regex:/^\d{4}-\d{2}$/'],
        ]);
        [$year, $month] = array_map('intval', explode('-', $validated['period']));
        if (! checkdate($month, 1, $year)) {

            return response()->json(['error' => [
                'code' => 'invalid_statement_period',
                'message' => 'The statement period must be a valid YYYY-MM month.',
            ]], 422);
        }
        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {

            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }
        $periodStart = sprintf('%04d-%02d-01', $year, $month);
        $periodEnd = (new DateTimeImmutable($periodStart, new DateTimeZone('UTC')))
            ->modify('last day of this month')->format('Y-m-d');

        try {
            $result = DB::transaction(function () use (
                $request,
                $organizationId,
                $validated,
                $idempotencyKey,
                $periodStart,
                $periodEnd,
            ): array {
                DB::table('organizations')->where('id', $organizationId)->lockForUpdate()->first();
                $this->requireManager($request, $organizationId);

                $existingRequest = DB::table('shift_pay_monthly_statements')
                    ->where('organization_id', $organizationId)
                    ->where('issued_by_user_id', $request->user()->id)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
                if ($existingRequest !== null) {
                    $hash = $this->requestHash($validated, $existingRequest->statement_snapshot);
                    if (! hash_equals($existingRequest->request_hash, $hash)) {
                        throw new ConflictHttpException('Idempotency key was already used for a different monthly statement.');
                    }

                    return ['row' => $existingRequest, 'created' => false];
                }

                $existingPeriod = DB::table('shift_pay_monthly_statements')
                    ->where('organization_id', $organizationId)
                    ->where('employee_id', $validated['employee_id'])
                    ->whereDate('period_start', $periodStart)
                    ->orderByDesc('version')
                    ->first();
                if ($existingPeriod !== null) {
                    throw new ConflictHttpException(
                        'A statement has already been issued for this employee and month. Use the correction workflow; issued statements are immutable.',
                    );
                }

                $snapshot = $this->buildSnapshot(
                    $organizationId,
                    $validated['employee_id'],
                    $periodStart,
                    $periodEnd,
                );
                $requestHash = $this->requestHash($validated, $snapshot);
                $now = now();
                $id = (string) Str::uuid();
                DB::table('shift_pay_monthly_statements')->insert([
                    'id' => $id,
                    'organization_id' => $organizationId,
                    'employee_id' => $validated['employee_id'],
                    'period_start' => $periodStart,
                    'period_end' => $periodEnd,
                    'version' => 1,
                    'status' => 'issued',
                    'issued_by_user_id' => $request->user()->id,
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'currency_code' => $snapshot['currency_code'],
                    'total_amount' => $snapshot['total_amount'],
                    'line_count' => count($snapshot['lines']),
                    'statement_snapshot' => json_encode($snapshot, JSON_THROW_ON_ERROR),
                    'issued_at' => $now,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                $row = DB::table('shift_pay_monthly_statements')->where('id', $id)->first();

                return ['row' => $row, 'created' => true];
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::table('shift_pay_monthly_statements')
                ->where('organization_id', $organizationId)
                ->where('issued_by_user_id', $request->user()->id)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null) {
                $hash = $this->requestHash($validated, $existing->statement_snapshot);
                if (! hash_equals($existing->request_hash, $hash)) {
                    throw new ConflictHttpException('Idempotency key was already used for a different monthly statement.');
                }

                return response()->json(['data' => $this->statementResponse($existing)]);
            }

            $existingPeriod = DB::table('shift_pay_monthly_statements')
                ->where('organization_id', $organizationId)
                ->where('employee_id', $validated['employee_id'])
                ->whereDate('period_start', $periodStart)
                ->orderByDesc('version')
                ->first();
            if ($existingPeriod !== null) {
                throw new ConflictHttpException(
                    'A statement has already been issued for this employee and month. Use the correction workflow; issued statements are immutable.',
                );
            }

            throw $exception;
        }

        return response()->json(
            ['data' => $this->statementResponse($result['row'])],
            $result['created'] ? 201 : 200,
        );
    }

    public function correct(
        Request $request,
        string $organizationId,
        string $statementId,
    ): JsonResponse {
        $this->requireManager($request, $organizationId);
        $validated = $request->validate([
            'reason' => ['required', 'string', 'min:1', 'max:1000'],
        ]);
        $reason = trim($validated['reason']);
        abort_if($reason === '', 422, 'A correction reason is required.');
        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {
            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }

        try {
            $result = DB::transaction(function () use (
                $request,
                $organizationId,
                $statementId,
                $reason,
                $idempotencyKey,
            ): array {
                DB::table('organizations')->where('id', $organizationId)->lockForUpdate()->first();
                $this->requireManager($request, $organizationId);
                $parent = DB::table('shift_pay_monthly_statements')
                    ->where('organization_id', $organizationId)
                    ->where('id', $statementId)
                    ->lockForUpdate()
                    ->first();
                abort_unless($parent !== null, 404, 'Monthly statement not found.');

                $input = [
                    'employee_id' => $parent->employee_id,
                    'period' => substr($parent->period_start, 0, 7),
                    'supersedes_statement_id' => $parent->id,
                    'correction_reason' => $reason,
                ];
                $existingRequest = DB::table('shift_pay_monthly_statements')
                    ->where('organization_id', $organizationId)
                    ->where('issued_by_user_id', $request->user()->id)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
                if ($existingRequest !== null) {
                    $hash = $this->requestHash($input, $existingRequest->statement_snapshot);
                    if (! hash_equals($existingRequest->request_hash, $hash)) {
                        throw new ConflictHttpException('Idempotency key was already used for a different monthly statement correction.');
                    }

                    return ['row' => $existingRequest, 'created' => false];
                }

                $latest = DB::table('shift_pay_monthly_statements')
                    ->where('organization_id', $organizationId)
                    ->where('employee_id', $parent->employee_id)
                    ->whereDate('period_start', $parent->period_start)
                    ->orderByDesc('version')
                    ->lockForUpdate()
                    ->first();
                abort_unless(
                    $latest !== null && (string) $latest->id === (string) $parent->id,
                    409,
                    'Only the latest statement version can be corrected.',
                );

                $snapshot = $this->buildSnapshot(
                    $organizationId,
                    $parent->employee_id,
                    $parent->period_start,
                    $parent->period_end,
                );
                $requestHash = $this->requestHash($input, $snapshot);
                $now = now();
                $id = (string) Str::uuid();
                DB::table('shift_pay_monthly_statements')->insert([
                    'id' => $id,
                    'organization_id' => $organizationId,
                    'employee_id' => $parent->employee_id,
                    'period_start' => $parent->period_start,
                    'period_end' => $parent->period_end,
                    'version' => ((int) $latest->version) + 1,
                    'supersedes_statement_id' => $parent->id,
                    'correction_reason' => $reason,
                    'status' => 'issued',
                    'issued_by_user_id' => $request->user()->id,
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'currency_code' => $snapshot['currency_code'],
                    'total_amount' => $snapshot['total_amount'],
                    'line_count' => count($snapshot['lines']),
                    'statement_snapshot' => json_encode($snapshot, JSON_THROW_ON_ERROR),
                    'issued_at' => $now,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                $row = DB::table('shift_pay_monthly_statements')->where('id', $id)->first();

                return ['row' => $row, 'created' => true];
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::table('shift_pay_monthly_statements')
                ->where('organization_id', $organizationId)
                ->where('issued_by_user_id', $request->user()->id)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null) {
                $input = [
                    'employee_id' => $existing->employee_id,
                    'period' => substr($existing->period_start, 0, 7),
                    'supersedes_statement_id' => $statementId,
                    'correction_reason' => $reason,
                ];
                $hash = $this->requestHash($input, $existing->statement_snapshot);
                if (hash_equals($existing->request_hash, $hash)) {
                    return response()->json(['data' => $this->statementResponse($existing)]);
                }
                throw new ConflictHttpException('Idempotency key was already used for a different monthly statement correction.');
            }
            throw $exception;
        }

        return response()->json(
            ['data' => $this->statementResponse($result['row'])],
            $result['created'] ? 201 : 200,
        );
    }

    public function show(Request $request, string $organizationId, string $statementId): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId): JsonResponse {
            $this->requireManager($request, $organizationId);
            $row = DB::table('shift_pay_monthly_statements')
                ->where('organization_id', $organizationId)
                ->where('id', $statementId)
                ->first();
            abort_unless($row !== null, 404, 'Monthly statement not found.');

            return response()->json(['data' => $this->statementResponse($row)]);
        
        });
    }

    private function buildSnapshot(
        string $organizationId,
        string $employeeId,
        string $periodStart,
        string $periodEnd,
    ): array {
        $employeeMembership = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('employee_id', $employeeId)
            ->where('status', 'active')
            ->lockForUpdate()
            ->first();
        abort_unless(
            $employeeMembership !== null,
            422,
            'The statement employee must be an active organization member.',
        );
        $employeeUserId = (string) $employeeMembership->user_id;
        $organizationRuleProfile = DB::table('organization_shift_pay_profiles')
            ->where('organization_id', $organizationId)
            ->lockForUpdate()
            ->first();

        $transfers = $this->reconciledTransfers(
            $organizationId,
            $employeeId,
            $periodStart,
            $periodEnd,
        );

        $confirmations = DB::table('shift_work_confirmations')
            ->where('organization_id', $organizationId)
            ->where('employee_id', $employeeId)
            ->where('status', 'approved')
            ->whereBetween('roster_date', [$periodStart, $periodEnd])
            ->orderBy('roster_date')
            ->orderBy('shift_type_id')
            ->orderBy('id')
            ->lockForUpdate()
            ->get();

        $lines = [];
        $currencies = [];
        $totalUnits = 0;
        $usedSalaryProfiles = [];
        $dailyWorkdays = [];
        $transferAssignmentKeys = [];
        foreach ($transfers as $transfer) {
            $transferAssignmentKeys[json_encode([
                $transfer->schedule_id,
                $transfer->recipient_assignment_id,
                $transfer->roster_date,
                $employeeId,
                $transfer->shift_type_id,
            ], JSON_THROW_ON_ERROR)] = true;
        }
        foreach ($confirmations as $confirmation) {
            $assignmentKey = json_encode([
                $confirmation->schedule_id,
                $confirmation->assignment_id,
                $confirmation->roster_date,
                $employeeId,
                $confirmation->shift_type_id,
            ], JSON_THROW_ON_ERROR);
            if (isset($transferAssignmentKeys[$assignmentKey])) {
                // A recipient transfer and its ordinary confirmation describe one assignment.
                // Prefer the independently verified transfer evidence; never pay it twice.
                continue;
            }
            abort_unless(
                (string) $confirmation->submitted_by_user_id !== (string) $confirmation->reviewed_by_user_id &&
                $confirmation->reviewed_by_user_id !== null &&
                $confirmation->reviewed_at !== null &&
                new DateTimeImmutable($confirmation->submitted_at, new DateTimeZone('UTC')) >=
                    new DateTimeImmutable($confirmation->scheduled_end_at, new DateTimeZone('UTC')) &&
                new DateTimeImmutable($confirmation->reviewed_at, new DateTimeZone('UTC')) >=
                    new DateTimeImmutable($confirmation->submitted_at, new DateTimeZone('UTC')),
                409,
                'An approved work confirmation has an invalid independent-review timeline.',
            );
            abort_unless(
                (string) $confirmation->submitted_by_user_id === $employeeUserId,
                409,
                'An approved work confirmation was not submitted by the employee account linked to this roster member.',
            );
            $assignment = $this->assertCurrentScheduleEvidence($confirmation);
            $profile = $this->effectiveProfile(
                $organizationId,
                $employeeId,
                $confirmation->roster_date,
            );
            abort_unless($profile !== null, 422, 'No effective compensation profile exists for an approved work date.');
            $currencies[$profile->currency_code] = true;
            $ruleCalculation = $this->calculateStatementRule(
                $employeeUserId,
                $organizationId,
                $profile,
                $confirmation->roster_date,
                $assignment,
                $confirmation->actual_hours === null ? null : (string) $confirmation->actual_hours,
                $organizationRuleProfile,
            );

            if ($profile->compensation_basis === 'hourly') {
                abort_unless(
                    $confirmation->actual_hours !== null &&
                    (float) $confirmation->actual_hours > 0 &&
                    (float) $confirmation->actual_hours <= 24,
                    422,
                    'Hourly compensation requires approved actual-hours evidence between 0 and 24 hours.',
                );
                $baseAmount = $this->multiplyRateByHours(
                    (string) $profile->base_amount,
                    (string) $confirmation->actual_hours,
                );
                $premiumAmount = $ruleCalculation['amount'] ?? '0.0000';
                $amountUnits = $this->decimalUnits($baseAmount) + $this->decimalUnits((string) $premiumAmount);
                $totalUnits += $amountUnits;
                $lines[] = array_merge([
                    'line_type' => 'worked_hours',
                    'evidence_type' => 'approved_work_confirmation',
                    'evidence_id' => $confirmation->id,
                    'assignment_id' => $confirmation->assignment_id,
                    'schedule_id' => $confirmation->schedule_id,
                    'schedule_generation' => (int) $confirmation->schedule_generation,
                    'schedule_fingerprint' => $confirmation->schedule_fingerprint,
                    'date' => $confirmation->roster_date,
                    'employee_id' => $confirmation->employee_id,
                    'shift_type_id' => $confirmation->shift_type_id,
                    'shift_code' => $confirmation->shift_code,
                    'location' => $confirmation->location,
                    'department' => $assignment['department'] ?? null,
                    'work_point' => $assignment['work_point'] ?? null,
                    'assignment_purpose' => $assignment['assignment_purpose'] ?? 'regularCoverage',
                    'profile_id' => $profile->id,
                    'profile_version' => (int) $profile->version,
                    'compensation_basis' => $profile->compensation_basis,
                    'payment_frequency' => $profile->payment_frequency,
                    'rate_source' => $ruleCalculation['rate_source'] ?? 'organization_employee_compensation_profile_hourly_rate',
                    'currency_code' => $profile->currency_code,
                    'base_hourly_rate' => number_format((float) $profile->base_amount, 4, '.', ''),
                    'actual_hours' => number_format((float) $confirmation->actual_hours, 2, '.', ''),
                    'base_amount' => $baseAmount,
                    'premium_amount' => $this->formatUnits($this->decimalUnits((string) $premiumAmount)),
                    'amount' => $this->formatUnits($amountUnits),
                    'submitted_at' => $confirmation->submitted_at,
                    'reviewed_at' => $confirmation->reviewed_at,
                    'reviewed_by_user_id' => (string) $confirmation->reviewed_by_user_id,
                ], $ruleCalculation['line_metadata'] ?? []);

                continue;
            }

            if ($profile->compensation_basis === 'daily') {
                abort_unless(
                    $confirmation->workday_units !== null,
                    422,
                    'Daily compensation requires manager-approved workday units for every approved shift.',
                );
                $workdayHundredths = $this->workdayHundredths((string) $confirmation->workday_units);
                $workdayKey = $profile->id.'|'.$confirmation->roster_date;
                if (! isset($dailyWorkdays[$workdayKey])) {
                    $dailyWorkdays[$workdayKey] = [
                        'profile' => $profile,
                        'date' => $confirmation->roster_date,
                        'units' => 0,
                        'confirmations' => [],
                    ];
                }
                $dailyWorkdays[$workdayKey]['units'] += $workdayHundredths;
                abort_unless(
                    $dailyWorkdays[$workdayKey]['units'] <= 100,
                    422,
                    'Approved workday units exceed one full workday for the employee and date.',
                );
                $dailyWorkdays[$workdayKey]['confirmations'][] = [
                    'confirmation' => $confirmation,
                    'assignment' => $assignment,
                ];

                if ($ruleCalculation !== null && $this->decimalUnits($ruleCalculation['amount']) > 0) {
                    $premiumUnits = $this->decimalUnits($ruleCalculation['amount']);
                    $totalUnits += $premiumUnits;
                    $lines[] = array_merge([
                        'line_type' => 'workday_premium',
                        'evidence_type' => 'approved_work_confirmation',
                        'evidence_id' => $confirmation->id,
                        'assignment_id' => $confirmation->assignment_id,
                        'date' => $confirmation->roster_date,
                        'employee_id' => $confirmation->employee_id,
                        'shift_type_id' => $confirmation->shift_type_id,
                        'shift_code' => $confirmation->shift_code,
                        'profile_id' => $profile->id,
                        'profile_version' => (int) $profile->version,
                        'compensation_basis' => $profile->compensation_basis,
                        'payment_frequency' => $profile->payment_frequency,
                        'rate_source' => $ruleCalculation['rate_source'],
                        'currency_code' => $profile->currency_code,
                        'amount' => $this->formatUnits($premiumUnits),
                        'submitted_at' => $confirmation->submitted_at,
                        'reviewed_at' => $confirmation->reviewed_at,
                        'reviewed_by_user_id' => (string) $confirmation->reviewed_by_user_id,
                    ], $ruleCalculation['line_metadata']);
                }

                continue;
            }

            if ($profile->compensation_basis === 'per_shift') {
                $amount = $ruleCalculation['amount'] ?? (string) $profile->base_amount;
                $amountUnits = $this->decimalUnits($amount);
                $totalUnits += $amountUnits;
                $lines[] = array_merge([
                    'line_type' => 'worked_shift',
                    'evidence_type' => 'approved_work_confirmation',
                    'evidence_id' => $confirmation->id,
                    'assignment_id' => $confirmation->assignment_id,
                    'schedule_id' => $confirmation->schedule_id,
                    'schedule_generation' => (int) $confirmation->schedule_generation,
                    'schedule_fingerprint' => $confirmation->schedule_fingerprint,
                    'date' => $confirmation->roster_date,
                    'employee_id' => $confirmation->employee_id,
                    'shift_type_id' => $confirmation->shift_type_id,
                    'shift_code' => $confirmation->shift_code,
                    'location' => $confirmation->location,
                    'department' => $assignment['department'] ?? null,
                    'work_point' => $assignment['work_point'] ?? null,
                    'assignment_purpose' => $assignment['assignment_purpose'] ?? 'regularCoverage',
                    'profile_id' => $profile->id,
                    'profile_version' => (int) $profile->version,
                    'employment_type' => $profile->shift_pay_rule_classification ?? 'dailyPaid',
                    'compensation_basis' => $profile->compensation_basis,
                    'payment_frequency' => $profile->payment_frequency,
                    'rate_source' => $ruleCalculation['rate_source'] ?? 'organization_employee_compensation_profile',
                    'currency_code' => $profile->currency_code,
                    'amount' => $this->formatUnits($amountUnits),
                    'submitted_at' => $confirmation->submitted_at,
                    'reviewed_at' => $confirmation->reviewed_at,
                    'reviewed_by_user_id' => (string) $confirmation->reviewed_by_user_id,
                ], $ruleCalculation['line_metadata'] ?? []);

                continue;
            }

            if ($profile->compensation_basis === 'per_task') {
                abort_unless(
                    is_string($confirmation->task_description) &&
                    trim($confirmation->task_description) !== '' &&
                    $confirmation->task_units !== null &&
                    $confirmation->accepted_task_units !== null,
                    422,
                    'Per-task compensation requires manager-accepted task evidence for every approved work confirmation.',
                );
                $reportedUnits = $this->taskUnitsHundredths((string) $confirmation->task_units);
                $acceptedUnits = $this->taskUnitsHundredths((string) $confirmation->accepted_task_units);
                abort_unless($acceptedUnits <= $reportedUnits, 409, 'Accepted task units exceed the employee-reported units.');
                $baseAmount = $this->multiplyRateByTaskUnits(
                    (string) $profile->base_amount,
                    (string) $confirmation->accepted_task_units,
                );
                $premiumAmount = $ruleCalculation['amount'] ?? '0.0000';
                $amountUnits = $this->decimalUnits($baseAmount) + $this->decimalUnits((string) $premiumAmount);
                $totalUnits += $amountUnits;
                $lines[] = array_merge([
                    'line_type' => 'accepted_task',
                    'evidence_type' => 'manager_accepted_task_units',
                    'evidence_id' => $confirmation->id,
                    'assignment_id' => $confirmation->assignment_id,
                    'schedule_id' => $confirmation->schedule_id,
                    'schedule_generation' => (int) $confirmation->schedule_generation,
                    'schedule_fingerprint' => $confirmation->schedule_fingerprint,
                    'date' => $confirmation->roster_date,
                    'employee_id' => $confirmation->employee_id,
                    'shift_type_id' => $confirmation->shift_type_id,
                    'shift_code' => $confirmation->shift_code,
                    'location' => $confirmation->location,
                    'department' => $assignment['department'] ?? null,
                    'work_point' => $assignment['work_point'] ?? null,
                    'assignment_purpose' => $assignment['assignment_purpose'] ?? 'regularCoverage',
                    'profile_id' => $profile->id,
                    'profile_version' => (int) $profile->version,
                    'compensation_basis' => $profile->compensation_basis,
                    'payment_frequency' => $profile->payment_frequency,
                    'rate_source' => 'organization_employee_compensation_profile_per_task_rate',
                    'currency_code' => $profile->currency_code,
                    'task_description' => trim($confirmation->task_description),
                    'reported_task_units' => number_format((float) $confirmation->task_units, 2, '.', ''),
                    'accepted_task_units' => number_format((float) $confirmation->accepted_task_units, 2, '.', ''),
                    'base_task_rate' => number_format((float) $profile->base_amount, 4, '.', ''),
                    'base_amount' => $baseAmount,
                    'premium_amount' => $this->formatUnits($this->decimalUnits((string) $premiumAmount)),
                    'amount' => $this->formatUnits($amountUnits),
                    'submitted_at' => $confirmation->submitted_at,
                    'reviewed_at' => $confirmation->reviewed_at,
                    'reviewed_by_user_id' => (string) $confirmation->reviewed_by_user_id,
                ], $ruleCalculation['line_metadata'] ?? []);

                continue;
            }

            if ($profile->compensation_basis === 'monthly_salary') {
                $usedSalaryProfiles[$profile->id] = $profile;
                if ($ruleCalculation !== null) {
                    $amountUnits = $this->decimalUnits($ruleCalculation['amount']);
                    $totalUnits += $amountUnits;
                    $lines[] = array_merge([
                        'line_type' => 'worked_shift_rule',
                        'evidence_type' => 'approved_work_confirmation',
                        'evidence_id' => $confirmation->id,
                        'assignment_id' => $confirmation->assignment_id,
                        'schedule_id' => $confirmation->schedule_id,
                        'schedule_generation' => (int) $confirmation->schedule_generation,
                        'schedule_fingerprint' => $confirmation->schedule_fingerprint,
                        'date' => $confirmation->roster_date,
                        'employee_id' => $confirmation->employee_id,
                        'shift_type_id' => $confirmation->shift_type_id,
                        'shift_code' => $confirmation->shift_code,
                        'location' => $confirmation->location,
                        'department' => $assignment['department'] ?? null,
                        'work_point' => $assignment['work_point'] ?? null,
                        'assignment_purpose' => $assignment['assignment_purpose'] ?? 'regularCoverage',
                        'profile_id' => $profile->id,
                        'profile_version' => (int) $profile->version,
                        'employment_type' => $profile->shift_pay_rule_classification ?? 'salaried',
                        'compensation_basis' => $profile->compensation_basis,
                        'rate_source' => $ruleCalculation['rate_source'],
                        'currency_code' => $profile->currency_code,
                        'amount' => $this->formatUnits($amountUnits),
                    ], $ruleCalculation['line_metadata']);

                }

                continue;
            }

            abort(422, 'This statement basis requires actual-hour, workday, or accepted-task evidence that is not yet supported. No partial statement was issued.');
        }

        foreach ($dailyWorkdays as $dailyWorkday) {
            $profile = $dailyWorkday['profile'];
            $workdayUnits = (int) $dailyWorkday['units'];
            $amount = $this->multiplyRateByHundredths((string) $profile->base_amount, $workdayUnits);
            $amountUnits = $this->decimalUnits($amount);
            $totalUnits += $amountUnits;
            $confirmationsForDay = $dailyWorkday['confirmations'];
            $lines[] = [
                'line_type' => 'worked_day',
                'evidence_type' => 'approved_work_confirmation_day_aggregate',
                'evidence_id' => implode(',', array_map(
                    static fn (array $entry): string => (string) $entry['confirmation']->id,
                    $confirmationsForDay,
                )),
                'evidence_ids' => array_map(
                    static fn (array $entry): string => (string) $entry['confirmation']->id,
                    $confirmationsForDay,
                ),
                'assignment_ids' => array_map(
                    static fn (array $entry): string => (string) $entry['confirmation']->assignment_id,
                    $confirmationsForDay,
                ),
                'date' => $dailyWorkday['date'],
                'employee_id' => $employeeId,
                'profile_id' => $profile->id,
                'profile_version' => (int) $profile->version,
                'compensation_basis' => 'daily',
                'payment_frequency' => $profile->payment_frequency,
                'rate_source' => 'organization_employee_compensation_profile_daily_rate',
                'currency_code' => $profile->currency_code,
                'workday_units' => number_format($workdayUnits / 100, 2, '.', ''),
                'base_daily_rate' => number_format((float) $profile->base_amount, 4, '.', ''),
                'amount' => $this->formatUnits($amountUnits),
            ];
        }

        foreach ($transfers as $transfer) {
            abort_unless(
                (string) $transfer->recipient_user_id === $employeeUserId,
                409,
                'A fulfilled transfer recipient does not match the employee account linked to this roster member.',
            );
            $profile = $this->effectiveProfile($organizationId, $employeeId, $transfer->roster_date);
            abort_unless($profile !== null, 422, 'No effective compensation profile exists for a fulfilled transferred shift.');
            $currencies[$profile->currency_code] = true;
            $assignment = [
                'shift_type_id' => $transfer->shift_type_id,
                'department' => $transfer->department,
                'work_point' => $transfer->work_point,
                'assignment_purpose' => $transfer->assignment_purpose,
                'location' => $transfer->location,
                'holiday_name' => $transfer->holiday_name,
            ];
            $ruleCalculation = $this->calculateStatementRule(
                $employeeUserId,
                $organizationId,
                $profile,
                $transfer->roster_date,
                $assignment,
                null,
                $organizationRuleProfile,
            );
            $amountUnits = 0;
            if ($profile->compensation_basis === 'per_shift') {
                $amount = $ruleCalculation['amount'] ?? (string) $profile->base_amount;
                $amountUnits = $this->decimalUnits($amount);
                $totalUnits += $amountUnits;
            } elseif ($profile->compensation_basis === 'monthly_salary') {
                $usedSalaryProfiles[$profile->id] = $profile;
                if ($ruleCalculation !== null) {
                    $amountUnits = $this->decimalUnits($ruleCalculation['amount']);
                    $totalUnits += $amountUnits;
                }
            } else {
                abort(422, 'This transferred shift basis requires actual-hour, workday, or accepted-task evidence that is not yet supported. No partial statement was issued.');
            }

            $lines[] = array_merge([
                'line_type' => 'transferred_shift',
                'evidence_type' => 'verified_fulfilled_shift_transfer',
                'evidence_id' => $transfer->transaction_id.':'.$transfer->transfer_key,
                'transaction_id' => $transfer->transaction_id,
                'transfer_id' => $transfer->transfer_key,
                'assignment_id' => $transfer->recipient_assignment_id,
                'schedule_id' => $transfer->schedule_id,
                'schedule_generation' => (int) $transfer->schedule_generation,
                'schedule_fingerprint' => $transfer->schedule_fingerprint,
                'date' => $transfer->roster_date,
                'employee_id' => $employeeId,
                'shift_type_id' => $transfer->shift_type_id,
                'shift_code' => $transfer->shift_code,
                'location' => $transfer->location,
                'department' => $transfer->department,
                'work_point' => $transfer->work_point,
                'assignment_purpose' => $transfer->assignment_purpose,
                'profile_id' => $profile->id,
                'profile_version' => (int) $profile->version,
                'employment_type' => $profile->shift_pay_rule_classification ?? 'dailyPaid',
                'compensation_basis' => $profile->compensation_basis,
                'payment_frequency' => $profile->payment_frequency,
                'rate_source' => $ruleCalculation['rate_source'] ?? 'organization_employee_compensation_profile',
                'currency_code' => $profile->currency_code,
                'amount' => $this->formatUnits($amountUnits),
                'calendar_event_id' => $transfer->event_id,
                'calendar_event_etag' => $transfer->verified_etag,
                'calendar_event_verified_at' => $transfer->verified_at,
                'verification_fingerprint' => $transfer->verification_fingerprint,
                'fulfilled_at' => $transfer->fulfilled_at,
            ], $ruleCalculation['line_metadata'] ?? []);
        }

        foreach ($usedSalaryProfiles as $profile) {
            abort_unless(
                $profile->effective_from <= $periodStart &&
                ($profile->effective_to === null || $profile->effective_to >= $periodEnd),
                422,
                'A monthly salary profile must cover the entire statement month; mid-month proration is not configured.',
            );
            $currencies[$profile->currency_code] = true;
            $amountUnits = $this->decimalUnits((string) $profile->base_amount);
            $totalUnits += $amountUnits;
            $lines[] = [
                'line_type' => 'monthly_base_salary',
                'evidence_type' => 'effective_compensation_profile',
                'evidence_id' => $profile->id,
                'profile_id' => $profile->id,
                'profile_version' => (int) $profile->version,
                'compensation_basis' => $profile->compensation_basis,
                'payment_frequency' => $profile->payment_frequency,
                'rate_source' => 'organization_employee_compensation_profile',
                'currency_code' => $profile->currency_code,
                'amount' => $this->formatUnits($amountUnits),
                'period_start' => $periodStart,
                'period_end' => $periodEnd,
            ];
        }

        if ($currencies === []) {
            $profile = $this->effectiveProfile($organizationId, $employeeId, $periodStart);
            abort_unless($profile !== null, 422, 'Configure an effective compensation profile before issuing a statement.');
            $currencies[$profile->currency_code] = true;
            if ($profile->compensation_basis === 'monthly_salary') {
                abort_unless(
                    $profile->effective_from <= $periodStart &&
                    ($profile->effective_to === null || $profile->effective_to >= $periodEnd),
                    422,
                    'A monthly salary profile must cover the entire statement month; mid-month proration is not configured.',
                );
                $amountUnits = $this->decimalUnits((string) $profile->base_amount);
                $totalUnits += $amountUnits;
                $lines[] = [
                    'line_type' => 'monthly_base_salary',
                    'evidence_type' => 'effective_compensation_profile',
                    'evidence_id' => $profile->id,
                    'profile_id' => $profile->id,
                    'profile_version' => (int) $profile->version,
                    'compensation_basis' => $profile->compensation_basis,
                    'payment_frequency' => $profile->payment_frequency,
                    'rate_source' => 'organization_employee_compensation_profile',
                    'currency_code' => $profile->currency_code,
                    'amount' => $this->formatUnits($amountUnits),
                    'period_start' => $periodStart,
                    'period_end' => $periodEnd,
                ];
            } else {
                abort_unless(
                    $profile->compensation_basis === 'per_shift',
                    422,
                    'A zero-work statement currently requires a per-shift or full-month salary profile.',
                );
            }
        }
        abort_unless(count($currencies) === 1, 422, 'A statement cannot combine multiple currencies. Issue separate statements after configuring one currency per employee and period.');

        abort_unless(
            $totalUnits <= 99_999_999_999_999,
            422,
            'The statement total exceeds the supported decimal precision.',
        );

        $currency = (string) array_key_first($currencies);

        return [
            'schema_version' => 1,
            'organization_id' => $organizationId,
            'employee_id' => $employeeId,
            'period_start' => $periodStart,
            'period_end' => $periodEnd,
            'currency_code' => $currency,
            'calculation_policy' => 'approved_evidence_only_v1',
            'total_amount' => $this->formatUnits($totalUnits),
            'lines' => $lines,
            'reconciliation' => [
                'line_count' => count($lines),
                'total_amount' => $this->formatUnits($totalUnits),
            ],
        ];
    }

    private function assertCurrentScheduleEvidence(object $confirmation): array
    {
        $link = DB::table('organization_schedule_links')
            ->where('organization_id', $confirmation->organization_id)
            ->where('schedule_id', $confirmation->schedule_id)
            ->lockForUpdate()
            ->first();
        $schedule = DB::table('schedule_records')
            ->where('owner_user_id', $confirmation->schedule_owner_user_id)
            ->where('schedule_id', $confirmation->schedule_id)
            ->where('state', 'live')
            ->lockForUpdate()
            ->first();
        abort_unless(
            $link !== null && $schedule !== null &&
            (int) $link->schedule_generation === (int) $confirmation->schedule_generation &&
            hash_equals((string) $link->schedule_fingerprint, (string) $confirmation->schedule_fingerprint) &&
            (int) $schedule->generation === (int) $confirmation->schedule_generation &&
            hash_equals((string) $schedule->fingerprint, (string) $confirmation->schedule_fingerprint),
            409,
            'An approved work confirmation refers to a stale or unavailable roster revision.',
        );

        try {
            $payload = $this->decodeSchedulePayload($schedule->schedule_payload);
        } catch (\Throwable) {
            abort(409, 'The canonical Schedule payload cannot be verified for payroll calculation.');
        }
        $assignment = $this->assignmentMatcher->resolve(
            $payload,
            $confirmation->schedule_id,
            $confirmation->roster_date,
            $confirmation->employee_id,
            $confirmation->shift_type_id,
            $confirmation->location,
        );
        abort_unless(
            ($assignment['status'] ?? null) === 'matched' &&
            hash_equals((string) $confirmation->assignment_id, (string) $assignment['assignment_id']) &&
            hash_equals((string) $confirmation->shift_code, (string) $assignment['shift_code']),
            409,
            'The approved work confirmation no longer matches one exact canonical roster assignment.',
        );

        return $assignment;
    }

    private function calculateStatementRule(
        string $userId,
        string $organizationId,
        object $compensationProfile,
        string $date,
        array $assignment,
        ?string $actualHours,
        ?object $organizationRuleProfile,
    ): ?array {
        DB::table('users')->where('id', $userId)->lockForUpdate()->first();
        $personalProfile = DB::table('user_shift_pay_profiles')
            ->where('user_id', $userId)
            ->lockForUpdate()
            ->first();
        if ($personalProfile === null && $organizationRuleProfile === null) {
            return null;
        }

        $mode = $personalProfile->mode ?? 'organization';
        $profileOrganizationId = $personalProfile->organization_id ?? $organizationId;
        if (in_array($mode, ['organization', 'hybrid'], true)) {
            abort_unless(
                (string) $profileOrganizationId === $organizationId,
                422,
                'The employee Shift Pay rule profile is linked to a different organization.',
            );
        }

        $personalRules = $this->decodeArray($personalProfile->personal_rules ?? null);
        $organizationRules = $this->decodeArray($organizationRuleProfile->rules ?? null);
        if (($mode === 'personal' && $personalRules === []) ||
            ($mode === 'organization' && $organizationRules === []) ||
            ($mode === 'hybrid' && $personalRules === [] && $organizationRules === [])) {
            return null;
        }
        $weeklyDaysOff = $this->decodeArray($organizationRuleProfile->weekly_days_off ?? null);
        $dateOverrides = $this->decodeArray($organizationRuleProfile->date_overrides ?? null);
        if (! array_key_exists($date, $dateOverrides) && ! empty($assignment['holiday_name'])) {
            $dateOverrides[$date] = 'festival';
        }

        $profile = [
            'mode' => $mode,
            'organization_id' => $profileOrganizationId,
            'hybrid_priority' => $personalProfile->hybrid_priority ?? 'requireSelection',
            'currency_code' => $personalProfile->currency_code ?? 'THB',
            'decimal_places' => (int) ($personalProfile->decimal_places ?? 2),
            'version' => (int) ($personalProfile->version ?? 0),
            'organization_version' => (int) ($organizationRuleProfile->version ?? 0),
            'organization_currency_code' => $organizationRuleProfile->currency_code ?? 'THB',
            'organization_decimal_places' => (int) ($organizationRuleProfile->decimal_places ?? 2),
        ];
        $input = [
            'date' => $date,
            'employment_type' => $compensationProfile->shift_pay_rule_classification ?? 'dailyPaid',
            'shift_type_id' => $assignment['shift_type_id'],
            'hours' => $actualHours === null ? 0.0 : (float) $actualHours,
            'department' => $assignment['department'] ?? null,
            'location' => $assignment['location'] ?? null,
            'work_point' => $assignment['work_point'] ?? null,
            'assignment_purpose' => $assignment['assignment_purpose'] ?? 'regularCoverage',
            'weekly_days_off' => $weeklyDaysOff,
            'date_overrides' => $dateOverrides,
        ];
        $calculation = $this->calculator->calculate(
            $input,
            $personalRules,
            $organizationRules,
            $profile,
        );
        $result = $calculation['result'] ?? [];
        $status = $result['status'] ?? null;
        if (
            $status === 'no_matching_rule' &&
            in_array($compensationProfile->compensation_basis, ['monthly_salary', 'hourly', 'daily', 'per_task'], true)
        ) {
            return null;
        }
        if ($status !== 'calculated') {
            $message = match ($status) {
                'source_selection_required' => 'Hybrid Shift Pay rules matched both sources. Set an explicit Personal-first or Organization-first priority before issuing this statement.',
                'no_matching_rule' => 'No effective Shift Pay rule matches an approved work assignment. Add a rule or correct its shift/day/department/location scope.',
                default => 'Shift Pay rules are invalid or conflicting. Correct the rules before issuing this statement.',
            };
            abort(422, $message);
        }

        $selectedRule = $calculation['selected_rule'] ?? null;
        abort_unless(is_array($selectedRule), 422, 'The Shift Pay calculation did not return one exact matched rule.');
        if (isset($selectedRule['hourly_rate']) && ! isset($selectedRule['fixed_amount'])) {
            abort(422, 'Hourly Shift Pay rules require approved actual-hours evidence. Scheduled shift duration is not treated as actual work time.');
        }
        $currencyCode = (string) ($result['currency_code'] ?? '');
        abort_unless(
            $currencyCode !== '' && hash_equals((string) $compensationProfile->currency_code, $currencyCode),
            422,
            'The selected Shift Pay rule currency must match the effective employment compensation profile currency.',
        );

        return [
            'amount' => (string) $result['amount'],
            'rate_source' => (string) $result['source'].'_shift_pay_rule',
            'line_metadata' => [
                'rule_id' => $result['rule_id'] ?? null,
                'rule_source' => $result['source'] ?? null,
                'rule_profile_version' => $personalProfile === null ? null : (int) $personalProfile->version,
                'organization_rule_profile_version' => $organizationRuleProfile === null
                    ? null
                    : (int) $organizationRuleProfile->version,
                'workday_policy_version' => $organizationRuleProfile === null
                    ? null
                    : (int) $organizationRuleProfile->version,
                'day_category' => $result['day_category'] ?? null,
                'treatment' => $result['treatment'] ?? null,
                'compensates_shift_type_id' => $selectedRule['compensates_shift_type_id'] ?? null,
                'selected_rule_snapshot' => $selectedRule,
                'source_versions' => $calculation['source_versions'] ?? [],
                'weekly_days_off_snapshot' => $weeklyDaysOff,
                'date_overrides_snapshot' => $dateOverrides,
            ],
        ];
    }

    /**
     * Multiply a four-decimal currency rate by hours recorded to two decimals.
     * Integer arithmetic avoids binary floating-point rounding in payable amounts.
     */
    private function workdayHundredths(string $units): int
    {
        if (! preg_match('/^(0|1)(?:\.(\d{1,2}))?$/', $units, $matches)) {
            abort(422, 'Workday units must be a decimal value between 0.01 and 1.00.');
        }
        $hundredths = ((int) $matches[1] * 100) + (int) str_pad($matches[2] ?? '', 2, '0');
        abort_unless($hundredths > 0 && $hundredths <= 100, 422, 'Workday units must be greater than zero and no more than one.');

        return $hundredths;
    }

    private function multiplyRateByHundredths(string $rate, int $hundredths): string
    {
        abort_unless($hundredths > 0 && $hundredths <= 100, 422, 'Workday units are outside the supported range.');
        $rateUnits = $this->decimalUnits($rate);
        $amountUnits = intdiv(($rateUnits * $hundredths) + 50, 100);
        abort_unless($amountUnits <= 99_999_999_999_999, 422, 'The daily payable amount exceeds supported decimal precision.');

        return $this->formatUnits($amountUnits);
    }

    private function taskUnitsHundredths(string $units): int
    {
        if (! preg_match('/^(?:0|[1-9]\\d{0,3}|10000)(?:\\.(\\d{1,2}))?$/', $units, $matches)) {
            abort(422, 'Task units must be a positive decimal value with at most two places.');
        }
        $whole = (int) explode('.', $units)[0];
        $hundredths = ($whole * 100) + (int) str_pad($matches[1] ?? '', 2, '0');
        abort_unless($hundredths > 0 && $hundredths <= 1_000_000, 422, 'Task units are outside the supported range.');

        return $hundredths;
    }

    private function multiplyRateByTaskUnits(string $rate, string $units): string
    {
        $rateUnits = $this->decimalUnits($rate);
        $taskHundredths = $this->taskUnitsHundredths($units);
        abort_unless(
            $rateUnits <= intdiv(PHP_INT_MAX - 50, $taskHundredths),
            422,
            'The per-task payable amount exceeds supported precision.',
        );
        $amountUnits = intdiv(($rateUnits * $taskHundredths) + 50, 100);
        abort_unless($amountUnits <= 99_999_999_999_999, 422, 'The per-task payable amount exceeds supported decimal precision.');

        return $this->formatUnits($amountUnits);
    }

    private function multiplyRateByHours(string $rate, string $hours): string
    {
        $rateUnits = $this->decimalUnits($rate);
        if (! preg_match('/^(\\d{1,2})(?:\\.(\\d{1,2}))?$/', $hours, $matches)) {
            abort(422, 'Actual hours must use a decimal value with at most two places.');
        }
        $hoursHundredths = ((int) $matches[1] * 100) + (int) str_pad($matches[2] ?? '', 2, '0');
        abort_unless($hoursHundredths > 0 && $hoursHundredths <= 2400, 422, 'Actual hours must be greater than zero and no more than 24.');
        $amountUnits = intdiv(($rateUnits * $hoursHundredths) + 50, 100);
        abort_unless($amountUnits <= 99_999_999_999_999, 422, 'The hourly payable amount exceeds supported decimal precision.');

        return $this->formatUnits($amountUnits);
    }

    private function utcIsoTimestamp(string $value): string
    {
        return (new DateTimeImmutable($value, new DateTimeZone('UTC')))
            ->setTimezone(new DateTimeZone('UTC'))
            ->format('Y-m-d\\TH:i:s.u\\Z');
    }

    private function decodeSchedulePayload(string $payload): array
    {
        if (str_starts_with($payload, 'enc:v1:')) {
            $payload = Crypt::decryptString(substr($payload, strlen('enc:v1:')));
        }

        return json_decode($payload, true, 512, JSON_THROW_ON_ERROR);
    }

    private function decodeArray(?string $json): array
    {
        return $json === null ? [] : json_decode($json, true, 512, JSON_THROW_ON_ERROR);
    }

    private function effectiveProfile(string $organizationId, string $employeeId, string $date): ?object
    {

        return DB::table('employee_compensation_profiles')
            ->where('organization_id', $organizationId)
            ->where('employee_id', $employeeId)
            ->whereDate('effective_from', '<=', $date)
            ->where(function ($query) use ($date): void {
                $query->whereNull('effective_to')->orWhereDate('effective_to', '>=', $date);
            })
            ->orderByDesc('effective_from')
            ->orderByDesc('version')
            ->orderByDesc('created_at')
            ->lockForUpdate()
            ->first();
    }

    private function reconciledTransfers(
        string $organizationId,
        string $employeeId,
        string $periodStart,
        string $periodEnd,
    ): array {
        $organization = DB::table('organizations')->where('id', $organizationId)->first();
        abort_unless(
            $organization !== null &&
            is_string($organization->roster_timezone) &&
            trim($organization->roster_timezone) !== '',
            422,
            'Configure the organization roster timezone before issuing a monthly statement.',
        );
        try {
            $timezone = new DateTimeZone($organization->roster_timezone);
        } catch (\Throwable) {
            abort(422, 'The organization roster timezone is invalid.');
        }
        $start = (new DateTimeImmutable($periodStart.' 00:00:00', $timezone))
            ->modify('-1 day')->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
        $end = (new DateTimeImmutable($periodEnd.' 23:59:59', $timezone))
            ->modify('+1 day')->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
        $candidates = DB::table('shift_transaction_transfers as transfer')
            ->join('shift_transactions as tx', 'tx.id', '=', 'transfer.transaction_id')
            ->where('tx.organization_id', $organizationId)
            ->whereIn('tx.status', ['approved', 'completed'])
            ->where('transfer.to_employee_id', $employeeId)
            ->whereBetween('transfer.starts_at', [$start, $end])
            // Serialize statement issuance against transfer fulfillment, Calendar
            // verification, and transaction state transitions. Both rows are
            // changed under the transaction row lock in ShiftTransactionService.
            ->lockForUpdate()
            ->get([
                'transfer.*',
                'tx.id as transaction_id',
                'tx.status as transaction_status',
                'tx.sync_status',
                'tx.created_by_user_id',
                'tx.metadata',
            ]);

        $reconciled = [];
        foreach ($candidates as $transfer) {
            $localDate = (new DateTimeImmutable($transfer->starts_at, new DateTimeZone('UTC')))
                ->setTimezone($timezone)->format('Y-m-d');
            if ($localDate < $periodStart || $localDate > $periodEnd) {
                continue;
            }

            $failMessage = 'This month contains a transferred shift without complete recipient fulfillment, current Schedule revision and verified Google Calendar evidence.';
            abort_unless(
                $transfer->transaction_status === 'completed' &&
                $transfer->sync_status === 'synced' &&
                $transfer->fulfilled_at !== null &&
                ! DB::table('shift_transaction_transfers')
                    ->where('transaction_id', $transfer->transaction_id)
                    ->whereNull('fulfilled_at')
                    ->exists(),
                422,
                $failMessage,
            );
            abort_unless(
                is_string($transfer->shift_type_id) &&
                trim($transfer->shift_type_id) !== '' &&
                is_string($transfer->shift_code) &&
                trim($transfer->shift_code) !== '',
                422,
                'A transferred shift is missing its canonical pay classification.',
            );

            $metadata = is_string($transfer->metadata)
                ? json_decode($transfer->metadata, true)
                : [];
            $scheduleId = is_array($metadata) ? ($metadata['schedule_id'] ?? null) : null;
            abort_unless(is_string($scheduleId) && $scheduleId !== '', 409, 'The transferred shift has no authoritative Schedule identity.');
            $schedule = DB::table('schedule_records')
                ->where('owner_user_id', $transfer->created_by_user_id)
                ->where('schedule_id', $scheduleId)
                ->where('state', 'live')
                ->lockForUpdate()
                ->first();
            abort_unless($schedule !== null, 409, 'The transferred shift source Schedule is no longer live.');
            $creatorGoogleSubject = DB::table('users')
                ->where('id', $transfer->created_by_user_id)
                ->value('google_subject');
            $recipient = DB::table('shift_transaction_participants as participant')
                ->join('organization_memberships as membership', function ($join): void {
                    $join->on('membership.user_id', '=', 'participant.user_id')
                        ->on('membership.employee_id', '=', 'participant.employee_id');
                })
                ->where('participant.transaction_id', $transfer->transaction_id)
                ->where('participant.employee_id', $employeeId)
                ->where('participant.role', 'recipient')
                ->where('membership.organization_id', $organizationId)
                ->where('membership.status', 'active')
                ->lockForUpdate()
                ->first(['participant.user_id']);
            abort_unless($recipient !== null, 422, 'The transferred shift recipient account is not an active member for this employee identity.');
            $fulfillmentEvents = DB::table('shift_transaction_events')
                ->where('transaction_id', $transfer->transaction_id)
                ->where('event_type', 'fulfill')
                ->where('actor_user_id', $recipient->user_id)
                ->lockForUpdate()
                ->get(['event_data', 'occurred_at']);
            $recipientFulfilled = $fulfillmentEvents->contains(function ($event) use ($transfer): bool {
                $data = is_string($event->event_data) ? json_decode($event->event_data, true) : [];
                if (! is_array($data) || ($data['transfer_id'] ?? null) !== $transfer->transfer_key) {

                    return false;
                }
                try {
                    $eventTime = new DateTimeImmutable($event->occurred_at, new DateTimeZone('UTC'));
                    $shiftEnd = new DateTimeImmutable($transfer->ends_at, new DateTimeZone('UTC'));
                    $fulfilledAt = new DateTimeImmutable($transfer->fulfilled_at, new DateTimeZone('UTC'));

                    return $eventTime >= $shiftEnd && $eventTime <= $fulfilledAt;
                } catch (\Throwable) {

                    return false;
                }
            });
            abort_unless($recipientFulfilled, 422, 'The recipient account must have a recorded fulfillment event for this exact transfer.');
            $mapping = DB::table('shift_transaction_calendar_events')
                ->where('transaction_id', $transfer->transaction_id)
                ->where('transfer_key', $transfer->transfer_key)
                ->lockForUpdate()
                ->first();
            abort_unless(
                $mapping !== null &&
                $mapping->provider === 'google' &&
                is_string($mapping->calendar_id) && $mapping->calendar_id !== '' &&
                is_string($mapping->event_id) && $mapping->event_id !== '' &&
                is_string($mapping->sync_id) &&
                preg_match('/^sce-[a-f0-9]{32}$/', $mapping->sync_id) === 1 &&
                $mapping->verification_status === 'verified' &&
                $mapping->verified_at !== null &&
                $mapping->verified_schedule_fingerprint !== null &&
                hash_equals((string) $schedule->fingerprint, (string) $mapping->verified_schedule_fingerprint) &&
                is_string($mapping->verification_fingerprint) &&
                preg_match('/^[a-f0-9]{64}$/', $mapping->verification_fingerprint) === 1 &&
                is_string($mapping->verified_etag) && $mapping->verified_etag !== '' &&
                is_string($creatorGoogleSubject) && $creatorGoogleSubject !== '' &&
                hash_equals($creatorGoogleSubject, (string) $mapping->verified_google_subject) &&
                new DateTimeImmutable($mapping->verified_at, new DateTimeZone('UTC')) <=
                    new DateTimeImmutable($transfer->fulfilled_at, new DateTimeZone('UTC')) &&
                new DateTimeImmutable($transfer->fulfilled_at, new DateTimeZone('UTC')) >=
                    new DateTimeImmutable($transfer->ends_at, new DateTimeZone('UTC')),
                422,
                $failMessage,
            );

            try {
                $payload = $this->decodeSchedulePayload($schedule->schedule_payload);
            } catch (\Throwable) {
                abort(409, 'The transferred shift source Schedule payload cannot be verified.');
            }
            $sourceAssignment = $this->fulfillmentMatcher->resolve(
                $payload,
                $scheduleId,
                [
                    'shift_id' => $transfer->shift_id,
                    'shift_type_id' => $transfer->shift_type_id,
                    'from_employee_id' => $transfer->from_employee_id,
                    'shift_code' => $transfer->shift_code,
                    'location' => $transfer->location,
                    'starts_at' => $this->utcIsoTimestamp($transfer->starts_at),
                    'ends_at' => $this->utcIsoTimestamp($transfer->ends_at),
                ],
                $timezone->getName(),
            );
            abort_unless(
                ($sourceAssignment['status'] ?? null) === 'matched' &&
                ($sourceAssignment['date'] ?? null) === $localDate,
                409,
                'The transferred shift does not resolve to one exact source Schedule assignment.',
            );

            $transfer->roster_date = $localDate;
            $transfer->recipient_user_id = (string) $recipient->user_id;
            $transfer->location = $sourceAssignment['location'] ?? $transfer->location;
            $transfer->recipient_assignment_id = hash('sha256', implode('|', [
                $scheduleId,
                $localDate,
                $employeeId,
                $transfer->shift_type_id,
                $transfer->location ?? '',
            ]));
            $transfer->department = $sourceAssignment['department'] ?? null;
            $transfer->work_point = $sourceAssignment['work_point'] ?? null;
            $transfer->assignment_purpose = $sourceAssignment['assignment_purpose'] ?? 'regularCoverage';
            $transfer->holiday_name = $sourceAssignment['holiday_name'] ?? null;
            $transfer->schedule_id = $scheduleId;
            $transfer->schedule_generation = (int) $schedule->generation;
            $transfer->schedule_fingerprint = $schedule->fingerprint;
            $transfer->event_id = $mapping->event_id;
            $transfer->verified_etag = $mapping->verified_etag;
            $transfer->verified_at = $mapping->verified_at;
            $transfer->verification_fingerprint = $mapping->verification_fingerprint;
            $reconciled[] = $transfer;
        }

        return $reconciled;
    }

    private function requestHash(array $validated, string|array $snapshot): string
    {
        $decodedSnapshot = is_string($snapshot)
            ? json_decode($snapshot, true, 512, JSON_THROW_ON_ERROR)
            : $snapshot;

        return hash('sha256', json_encode([
            'input' => $this->canonicalizeForHash($validated),
            'snapshot' => $this->canonicalizeForHash($decodedSnapshot),
        ], JSON_THROW_ON_ERROR));
    }

    /**
     * MySQL normalizes JSON object key order when persisting JSON columns.
     * Sort object keys recursively so idempotency hashes remain stable across
     * SQLite's text JSON and MySQL's native JSON representations.
     */
    private function canonicalizeForHash(mixed $value): mixed
    {
        if (! is_array($value)) {
            return $value;
        }

        if (array_is_list($value)) {
            return array_map(fn (mixed $item): mixed => $this->canonicalizeForHash($item), $value);
        }

        ksort($value, SORT_STRING);

        foreach ($value as $key => $item) {
            $value[$key] = $this->canonicalizeForHash($item);
        }

        return $value;
    }

    private function decimalUnits(string $amount): int
    {
        if (! preg_match('/^(\d{1,10})(?:\.(\d{1,4}))?$/', $amount, $matches)) {
            abort(422, 'A compensation amount has an unsupported decimal representation.');
        }

        return ((int) $matches[1] * 10_000) + (int) str_pad($matches[2] ?? '', 4, '0');
    }

    private function formatUnits(int $units): string
    {

        return intdiv($units, 10_000).'.'.str_pad((string) ($units % 10_000), 4, '0', STR_PAD_LEFT);
    }

    private function requireManager(Request $request, string $organizationId): object
    {
        DB::table('organizations')->where('id', $organizationId)->sharedLock()->first();
        $membership = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $request->user()->id)
            ->where('status', 'active')
            ->sharedLock()
            ->first();
        abort_unless(
            $membership !== null && in_array($membership->role, ['owner', 'admin'], true),
            403,
            'Organization owner or admin role is required to manage monthly statements.',
        );

        return $membership;
    }

    private function statementResponse(object $row): array
    {

        return [
            'id' => $row->id,
            'organization_id' => $row->organization_id,
            'employee_id' => $row->employee_id,
            'period_start' => $row->period_start,
            'period_end' => $row->period_end,
            'version' => (int) $row->version,
            'supersedes_statement_id' => $row->supersedes_statement_id,
            'correction_reason' => $row->correction_reason,
            'status' => $row->status,
            'currency_code' => $row->currency_code,
            'total_amount' => $this->formatUnits($this->decimalUnits((string) $row->total_amount)),
            'line_count' => (int) $row->line_count,
            'snapshot' => json_decode($row->statement_snapshot, true, 512, JSON_THROW_ON_ERROR),
            'issued_by_user_id' => (string) $row->issued_by_user_id,
            'issued_at' => (new DateTimeImmutable($row->issued_at, new DateTimeZone('UTC')))
                ->format('Y-m-d\\TH:i:s.u\\Z'),
        ];
    }
}
