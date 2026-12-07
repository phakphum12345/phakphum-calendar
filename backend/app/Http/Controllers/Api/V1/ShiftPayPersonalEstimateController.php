<?php

namespace App\Http\Controllers\Api\V1;

use DateTimeImmutable;
use DateTimeZone;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ShiftPayPersonalEstimateController
{
    private const MAX_AMOUNT_UNITS = 99_999_999_999_999;

    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'period' => ['sometimes', 'regex:/^\d{4}-\d{2}$/'],
            'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        if (isset($validated['period'])) {
            [$year, $month] = array_map('intval', explode('-', $validated['period']));
            abort_unless(checkdate($month, 1, $year), 422, 'The estimate period must be a valid YYYY-MM month.');
        }

        $query = DB::table('shift_pay_personal_estimates')
            ->where('user_id', $request->user()->id);
        if (isset($validated['period'])) {
            $query->whereDate('period_start', sprintf('%04d-%02d-01', $year, $month));
        }
        $rows = $query->orderByDesc('period_start')
            ->orderByDesc('created_at')
            ->limit((int) ($validated['limit'] ?? 50))
            ->get();

        return response()->json([
            'data' => $rows->map(fn (object $row): array => $this->estimateResponse($row))->all(),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'profile_id' => ['required', 'uuid'],
            'period' => ['required', 'regex:/^\d{4}-\d{2}$/'],
            'work_items' => ['sometimes', 'array', 'max:500'],
            'work_items.*' => ['required', 'array:date,shift_type_id,units,actual_hours,task_description'],
            'work_items.*.date' => ['required', 'date_format:Y-m-d'],
            'work_items.*.shift_type_id' => ['sometimes', 'nullable', 'string', 'max:128'],
            'work_items.*.units' => ['sometimes', 'numeric', 'min:0.0001', 'max:1000', 'decimal:0,4'],
            'work_items.*.actual_hours' => ['sometimes', 'numeric', 'min:0.01', 'max:24', 'decimal:0,2'],
            'work_items.*.task_description' => ['sometimes', 'nullable', 'string', 'max:500'],
        ]);

        [$year, $month] = array_map('intval', explode('-', $validated['period']));
        abort_unless(checkdate($month, 1, $year), 422, 'The estimate period must be a valid YYYY-MM month.');
        $periodStart = sprintf('%04d-%02d-01', $year, $month);
        $periodEnd = (new DateTimeImmutable($periodStart, new DateTimeZone('UTC')))
            ->modify('last day of this month')->format('Y-m-d');
        $items = $validated['work_items'] ?? [];
        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {
            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }
        $requestHash = hash('sha256', json_encode($validated, JSON_THROW_ON_ERROR));

        try {
            $result = DB::transaction(function () use (
                $request,
                $validated,
                $items,
                $periodStart,
                $periodEnd,
                $idempotencyKey,
                $requestHash,
            ): array {
                $userId = (string) $request->user()->id;
                DB::table('users')->where('id', $userId)->lockForUpdate()->first();

                $existing = DB::table('shift_pay_personal_estimates')
                    ->where('user_id', $userId)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
                if ($existing !== null) {
                    if (! hash_equals($existing->request_hash, $requestHash)) {
                        throw new ConflictHttpException('Idempotency key was already used for a different personal estimate.');
                    }

                    return ['row' => $existing, 'created' => false];
                }

                $profile = DB::table('employee_compensation_profiles')
                    ->where('id', $validated['profile_id'])
                    ->where('owner_user_id', $userId)
                    ->whereNull('organization_id')
                    ->lockForUpdate()
                    ->first();
                abort_unless($profile !== null, 404, 'Personal compensation profile not found.');

                $snapshot = $this->buildSnapshot($profile, $items, $periodStart, $periodEnd);
                $now = now();
                $id = (string) Str::uuid();
                DB::table('shift_pay_personal_estimates')->insert([
                    'id' => $id,
                    'user_id' => $userId,
                    'profile_id' => $profile->id,
                    'period_start' => $periodStart,
                    'period_end' => $periodEnd,
                    'status' => 'estimate',
                    'currency_code' => $profile->currency_code,
                    'total_amount' => $snapshot['total_amount'],
                    'line_count' => count($snapshot['lines']),
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'estimate_snapshot' => json_encode($snapshot, JSON_THROW_ON_ERROR),
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                $row = DB::table('shift_pay_personal_estimates')->where('id', $id)->first();

                return ['row' => $row, 'created' => true];
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::table('shift_pay_personal_estimates')
                ->where('user_id', $request->user()->id)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null && hash_equals($existing->request_hash, $requestHash)) {
                return response()->json(['data' => $this->estimateResponse($existing)]);
            }
            throw $exception;
        }

        return response()->json(
            ['data' => $this->estimateResponse($result['row'])],
            $result['created'] ? 201 : 200,
        );
    }

    /**
     * These calculations are explicitly self-reported estimates. They never use
     * organization work confirmations and must not be presented as approved pay.
     */
    private function buildSnapshot(
        object $profile,
        array $items,
        string $periodStart,
        string $periodEnd,
    ): array {
        $basis = (string) $profile->compensation_basis;
        $effectiveFrom = (string) $profile->effective_from;
        $effectiveTo = $profile->effective_to === null ? null : (string) $profile->effective_to;
        $lines = [];
        $totalUnits = 0;

        if ($basis === 'monthly_salary') {
            abort_unless(
                $effectiveFrom <= $periodStart && ($effectiveTo === null || $effectiveTo >= $periodEnd),
                422,
                'A personal monthly-salary estimate requires a profile effective for the full month. Partial-month proration is not configured.',
            );
            abort_if($items !== [], 422, 'Monthly-salary estimates use the configured full-month amount and do not accept shift work items.');
            $amountUnits = $this->decimalUnits((string) $profile->base_amount);
            $totalUnits = $amountUnits;
            $lines[] = [
                'line_type' => 'monthly_base_estimate',
                'evidence_type' => 'personal_profile',
                'date' => $periodStart,
                'units' => '1.0000',
                'unit' => 'month',
                'compensation_basis' => $basis,
                'profile_id' => $profile->id,
                'profile_version' => (int) $profile->version,
                'amount' => $this->formatUnits($amountUnits),
                'prorated' => false,
            ];
        } else {
            abort_unless($items !== [], 422, 'At least one self-reported work item is required for this compensation basis.');
            foreach ($items as $index => $item) {
                $date = (string) $item['date'];
                abort_unless(
                    $date >= $periodStart && $date <= $periodEnd,
                    422,
                    'Every work item date must belong to the selected estimate month.',
                );
                abort_unless(
                    $date >= $effectiveFrom && ($effectiveTo === null || $date <= $effectiveTo),
                    422,
                    'A work item date is outside the selected compensation profile effective dates.',
                );

                $quantityScaled = 10_000;
                $unitLabel = 'shift';
                $quantity = '1.0000';
                if ($basis === 'hourly') {
                    abort_unless(isset($item['actual_hours']), 422, 'Hourly estimates require self-reported actual_hours for every work item.');
                    abort_if(isset($item['units']) || isset($item['task_description']), 422, 'Hourly estimates accept actual_hours only.');
                    $quantityScaled = $this->hourQuantityScaled((string) $item['actual_hours']);
                    $quantity = $this->formatScaledQuantity($quantityScaled);
                    $unitLabel = 'hour';
                } elseif ($basis === 'daily' || $basis === 'per_task' || $basis === 'per_shift') {
                    abort_if(isset($item['actual_hours']), 422, 'actual_hours is only accepted for hourly profiles.');
                    if ($basis === 'per_shift' && ! isset($item['units'])) {
                        $quantity = '1.0000';
                    } else {
                        abort_unless(isset($item['units']), 422, 'This compensation basis requires units for every work item.');
                        $quantityScaled = $this->quantityScaled((string) $item['units']);
                        $quantity = $this->formatScaledQuantity($quantityScaled);
                    }
                    $unitLabel = match ($basis) {
                        'daily' => 'workday',
                        'per_task' => 'task_unit',
                        default => 'shift',
                    };
                    if ($basis === 'per_task') {
                        abort_unless(
                            is_string($item['task_description'] ?? null) && trim($item['task_description']) !== '',
                            422,
                            'Per-task estimates require a task description for every work item.',
                        );
                    } else {
                        abort_if(isset($item['task_description']), 422, 'Task descriptions are only accepted for per-task profiles.');
                    }
                } else {
                    abort(422, 'Unsupported personal compensation basis.');
                }

                $amountUnits = $this->multiplyRateByQuantity((string) $profile->base_amount, $quantityScaled);
                $totalUnits += $amountUnits;
                abort_unless($totalUnits <= self::MAX_AMOUNT_UNITS, 422, 'The personal estimate exceeds supported decimal precision.');
                $line = [
                    'line_type' => 'personal_work_estimate',
                    'evidence_type' => 'self_reported_unverified',
                    'work_item_index' => $index,
                    'date' => $date,
                    'shift_type_id' => $item['shift_type_id'] ?? null,
                    'units' => $quantity,
                    'unit' => $unitLabel,
                    'compensation_basis' => $basis,
                    'profile_id' => $profile->id,
                    'profile_version' => (int) $profile->version,
                    'base_rate' => (string) $profile->base_amount,
                    'amount' => $this->formatUnits($amountUnits),
                ];
                if ($basis === 'hourly') {
                    $line['actual_hours_self_reported'] = $quantity;
                }
                if ($basis === 'per_task') {
                    $line['task_description_self_reported'] = trim((string) $item['task_description']);
                }
                $lines[] = $line;
            }
        }

        return [
            'kind' => 'personal_shift_pay_estimate',
            'status' => 'estimate',
            'not_payroll_statement' => true,
            'organization_approval' => false,
            'work_evidence' => 'self_reported_unverified',
            'calculation_engine_version' => 'personal-estimate-v1',
            'profile' => [
                'id' => $profile->id,
                'employee_id' => $profile->employee_id,
                'version' => (int) $profile->version,
                'employment_relationship' => $profile->employment_relationship,
                'employment_term' => $profile->employment_term,
                'compensation_basis' => $basis,
                'payment_frequency' => $profile->payment_frequency,
                'effective_from' => $effectiveFrom,
                'effective_to' => $effectiveTo,
            ],
            'period_start' => $periodStart,
            'period_end' => $periodEnd,
            'currency_code' => $profile->currency_code,
            'total_amount' => $this->formatUnits($totalUnits),
            'line_count' => count($lines),
            'limitations' => [
                'self_reported_inputs_are_not_independently_verified',
                'not_an_organization_approved_payroll_statement',
                'not_a_payment_instruction_or_proof_of_payment',
                ...($basis === 'monthly_salary' ? ['partial_month_proration_is_not_configured'] : []),
            ],
            'lines' => $lines,
        ];
    }

    private function decimalUnits(string $amount): int
    {
        abort_unless(
            preg_match('/^(\d{1,10})(?:\.(\d{1,4}))?$/', $amount, $matches) === 1,
            422,
            'A compensation amount has an unsupported decimal representation.',
        );

        return ((int) $matches[1] * 10_000) + (int) str_pad($matches[2] ?? '', 4, '0');
    }

    private function quantityScaled(string $quantity): int
    {
        abort_unless(
            preg_match('/^(\d{1,4})(?:\.(\d{1,4}))?$/', $quantity, $matches) === 1,
            422,
            'A work quantity has an unsupported decimal representation.',
        );
        $scaled = ((int) $matches[1] * 10_000) + (int) str_pad($matches[2] ?? '', 4, '0');
        abort_unless($scaled > 0 && $scaled <= 10_000_000, 422, 'Work quantity must be greater than zero and no more than 1000.');

        return $scaled;
    }

    private function hourQuantityScaled(string $hours): int
    {
        abort_unless(
            preg_match('/^(\d{1,2})(?:\.(\d{1,2}))?$/', $hours, $matches) === 1,
            422,
            'Actual hours must use a decimal value with at most two places.',
        );
        $hundredths = ((int) $matches[1] * 100) + (int) str_pad($matches[2] ?? '', 2, '0');
        abort_unless($hundredths > 0 && $hundredths <= 2400, 422, 'Actual hours must be greater than zero and no more than 24.');

        return $hundredths * 100;
    }

    private function multiplyRateByQuantity(string $rate, int $quantityScaled): int
    {
        $rateUnits = $this->decimalUnits($rate);
        $wholeRate = intdiv($rateUnits, 10_000);
        $fractionalRate = $rateUnits % 10_000;
        $amountUnits = ($wholeRate * $quantityScaled)
            + intdiv(($fractionalRate * $quantityScaled) + 5_000, 10_000);
        abort_unless($amountUnits <= self::MAX_AMOUNT_UNITS, 422, 'The estimated amount exceeds supported decimal precision.');

        return $amountUnits;
    }

    private function formatScaledQuantity(int $quantityScaled): string
    {
        return intdiv($quantityScaled, 10_000).'.'.str_pad((string) ($quantityScaled % 10_000), 4, '0', STR_PAD_LEFT);
    }

    private function formatUnits(int $units): string
    {
        return intdiv($units, 10_000).'.'.str_pad((string) ($units % 10_000), 4, '0', STR_PAD_LEFT);
    }

    private function estimateResponse(object $row): array
    {
        return [
            'id' => $row->id,
            'profile_id' => $row->profile_id,
            'period_start' => $row->period_start,
            'period_end' => $row->period_end,
            'status' => $row->status,
            'currency_code' => $row->currency_code,
            'total_amount' => $this->formatUnits($this->decimalUnits((string) $row->total_amount)),
            'line_count' => (int) $row->line_count,
            'snapshot' => json_decode($row->estimate_snapshot, true, 512, JSON_THROW_ON_ERROR),
            'created_at' => $row->created_at,
        ];
    }
}
