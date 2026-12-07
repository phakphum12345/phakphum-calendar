<?php

namespace App\Http\Controllers\Api\V1;

use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ShiftPayPersonalStatementController
{
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'period' => ['sometimes', 'regex:/^\d{4}-\d{2}$/'],
            'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        if (isset($validated['period'])) {
            [$year, $month] = array_map('intval', explode('-', $validated['period']));
            abort_unless(checkdate($month, 1, $year), 422, 'The statement period must be a valid YYYY-MM month.');
        }

        $query = DB::table('shift_pay_personal_statements')
            ->where('user_id', $request->user()->id);
        if (isset($validated['period'])) {
            $query->whereDate('period_start', sprintf('%04d-%02d-01', $year, $month));
        }
        $rows = $query->orderByDesc('period_start')
            ->orderByDesc('version')
            ->limit((int) ($validated['limit'] ?? 50))
            ->get();

        return response()->json([
            'data' => $rows->map(fn (object $row): array => $this->statementResponse($row))->all(),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate(['estimate_id' => ['required', 'uuid']]);
        $userId = (string) $request->user()->id;
        $idempotencyKey = $this->idempotencyKey($request);
        $requestHash = $this->requestHash([
            'operation' => 'issue',
            'estimate_id' => $validated['estimate_id'],
        ]);

        try {
            $result = DB::transaction(function () use (
                $userId,
                $validated,
                $idempotencyKey,
                $requestHash,
            ): array {
                DB::table('users')->where('id', $userId)->lockForUpdate()->first();

                $existing = DB::table('shift_pay_personal_statements')
                    ->where('user_id', $userId)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
                if ($existing !== null) {
                    $this->assertSameRequest($existing, $requestHash);

                    return ['row' => $existing, 'created' => false];
                }

                $estimate = DB::table('shift_pay_personal_estimates')
                    ->where('id', $validated['estimate_id'])
                    ->where('user_id', $userId)
                    ->lockForUpdate()
                    ->first();
                abort_unless($estimate !== null, 404, 'Personal estimate not found.');
                $this->assertEstimate($estimate);

                $alreadyIssued = DB::table('shift_pay_personal_statements')
                    ->where('user_id', $userId)
                    ->where('estimate_id', $estimate->id)
                    ->first();
                abort_if($alreadyIssued !== null, 409, 'This personal estimate has already been issued in a statement.');

                $existingPeriod = DB::table('shift_pay_personal_statements')
                    ->where('user_id', $userId)
                    ->where('profile_id', $estimate->profile_id)
                    ->whereDate('period_start', $estimate->period_start)
                    ->where('version', 1)
                    ->first();
                abort_if($existingPeriod !== null, 409, 'A personal statement already exists for this month. Use the correction workflow.');

                $snapshot = $this->buildSnapshot($estimate);
                $now = now();
                $id = (string) Str::uuid();
                DB::table('shift_pay_personal_statements')->insert([
                    'id' => $id,
                    'user_id' => $userId,
                    'estimate_id' => $estimate->id,
                    'profile_id' => $estimate->profile_id,
                    'period_start' => $estimate->period_start,
                    'period_end' => $estimate->period_end,
                    'version' => 1,
                    'status' => 'issued',
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'currency_code' => $estimate->currency_code,
                    'total_amount' => $estimate->total_amount,
                    'line_count' => (int) $estimate->line_count,
                    'statement_snapshot' => json_encode($snapshot, JSON_THROW_ON_ERROR),
                    'issued_at' => $now,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                $row = DB::table('shift_pay_personal_statements')->where('id', $id)->first();

                return ['row' => $row, 'created' => true];
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::table('shift_pay_personal_statements')
                ->where('user_id', $userId)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null) {
                $this->assertSameRequest($existing, $requestHash);

                return response()->json(['data' => $this->statementResponse($existing)]);
            }
            $estimate = DB::table('shift_pay_personal_estimates')
                ->where('id', $validated['estimate_id'])
                ->where('user_id', $userId)
                ->first();
            if ($estimate !== null && DB::table('shift_pay_personal_statements')
                ->where('user_id', $userId)
                ->where(function ($query) use ($estimate): void {
                    $query->where('estimate_id', $estimate->id)
                        ->orWhere(function ($periodQuery) use ($estimate): void {
                            $periodQuery->where('profile_id', $estimate->profile_id)
                                ->whereDate('period_start', $estimate->period_start)
                                ->where('version', 1);
                        });
                })->exists()) {
                throw new ConflictHttpException('A personal statement already exists for this estimate or month.');
            }
            throw $exception;
        }

        return response()->json(
            ['data' => $this->statementResponse($result['row'])],
            $result['created'] ? 201 : 200,
        );
    }

    public function show(Request $request, string $statementId): JsonResponse
    {
        $row = DB::table('shift_pay_personal_statements')
            ->where('id', $statementId)
            ->where('user_id', $request->user()->id)
            ->first();
        abort_unless($row !== null, 404, 'Personal statement not found.');

        return response()->json(['data' => $this->statementResponse($row)]);
    }

    public function correct(Request $request, string $statementId): JsonResponse
    {
        $validated = $request->validate([
            'estimate_id' => ['required', 'uuid'],
            'reason' => ['required', 'string', 'min:1', 'max:1000'],
        ]);
        $reason = trim($validated['reason']);
        abort_if($reason === '', 422, 'A correction reason is required.');
        $userId = (string) $request->user()->id;
        $idempotencyKey = $this->idempotencyKey($request);
        $requestHash = $this->requestHash([
            'operation' => 'correction',
            'statement_id' => $statementId,
            'estimate_id' => $validated['estimate_id'],
            'reason' => $reason,
        ]);

        try {
            $result = DB::transaction(function () use (
                $userId,
                $statementId,
                $validated,
                $reason,
                $idempotencyKey,
                $requestHash,
            ): array {
                DB::table('users')->where('id', $userId)->lockForUpdate()->first();
                $existing = DB::table('shift_pay_personal_statements')
                    ->where('user_id', $userId)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
                if ($existing !== null) {
                    $this->assertSameRequest($existing, $requestHash);

                    return ['row' => $existing, 'created' => false];
                }

                $parent = DB::table('shift_pay_personal_statements')
                    ->where('id', $statementId)
                    ->where('user_id', $userId)
                    ->lockForUpdate()
                    ->first();
                abort_unless($parent !== null, 404, 'Personal statement not found.');

                $latest = DB::table('shift_pay_personal_statements')
                    ->where('user_id', $userId)
                    ->where('profile_id', $parent->profile_id)
                    ->whereDate('period_start', $parent->period_start)
                    ->orderByDesc('version')
                    ->lockForUpdate()
                    ->first();
                abort_unless(
                    $latest !== null && (string) $latest->id === (string) $parent->id,
                    409,
                    'Only the latest personal statement version can be corrected.',
                );

                $estimate = DB::table('shift_pay_personal_estimates')
                    ->where('id', $validated['estimate_id'])
                    ->where('user_id', $userId)
                    ->lockForUpdate()
                    ->first();
                abort_unless($estimate !== null, 404, 'Replacement personal estimate not found.');
                $this->assertEstimate($estimate);
                abort_unless(
                    $estimate->period_start === $parent->period_start &&
                    $estimate->period_end === $parent->period_end &&
                    $estimate->profile_id === $parent->profile_id,
                    422,
                    'A correction must use a new estimate for the same month and personal profile.',
                );
                abort_if(
                    DB::table('shift_pay_personal_statements')
                        ->where('user_id', $userId)
                        ->where('estimate_id', $estimate->id)
                        ->exists(),
                    409,
                    'This estimate has already been used by a personal statement.',
                );

                $snapshot = $this->buildSnapshot($estimate);
                $now = now();
                $id = (string) Str::uuid();
                DB::table('shift_pay_personal_statements')->insert([
                    'id' => $id,
                    'user_id' => $userId,
                    'estimate_id' => $estimate->id,
                    'profile_id' => $estimate->profile_id,
                    'period_start' => $parent->period_start,
                    'period_end' => $parent->period_end,
                    'version' => ((int) $latest->version) + 1,
                    'supersedes_statement_id' => $parent->id,
                    'correction_reason' => $reason,
                    'status' => 'issued',
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'currency_code' => $estimate->currency_code,
                    'total_amount' => $estimate->total_amount,
                    'line_count' => (int) $estimate->line_count,
                    'statement_snapshot' => json_encode($snapshot, JSON_THROW_ON_ERROR),
                    'issued_at' => $now,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                $row = DB::table('shift_pay_personal_statements')->where('id', $id)->first();

                return ['row' => $row, 'created' => true];
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::table('shift_pay_personal_statements')
                ->where('user_id', $userId)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null) {
                $this->assertSameRequest($existing, $requestHash);

                return response()->json(['data' => $this->statementResponse($existing)]);
            }
            $estimateAlreadyUsed = DB::table('shift_pay_personal_statements')
                ->where('user_id', $userId)
                ->where('estimate_id', $validated['estimate_id'])
                ->exists();
            $parent = DB::table('shift_pay_personal_statements')
                ->where('id', $statementId)
                ->where('user_id', $userId)
                ->first();
            $parentIsLatest = $parent !== null && DB::table('shift_pay_personal_statements')
                ->where('user_id', $userId)
                ->where('profile_id', $parent->profile_id)
                ->whereDate('period_start', $parent->period_start)
                ->orderByDesc('version')
                ->value('id') === $parent->id;
            if ($estimateAlreadyUsed || ($parent !== null && $parentIsLatest === false)) {
                throw new ConflictHttpException('The personal statement changed concurrently. Reload the latest version before retrying.');
            }
            throw $exception;
        }

        return response()->json(
            ['data' => $this->statementResponse($result['row'])],
            $result['created'] ? 201 : 200,
        );
    }

    private function assertEstimate(object $estimate): void
    {
        abort_unless($estimate->status === 'estimate', 422, 'Only a saved personal estimate can be issued.');
        $snapshot = json_decode((string) $estimate->estimate_snapshot, true, 512, JSON_THROW_ON_ERROR);
        abort_unless(
            ($snapshot['kind'] ?? null) === 'personal_shift_pay_estimate' &&
            ($snapshot['status'] ?? null) === 'estimate' &&
            ($snapshot['not_payroll_statement'] ?? false) === true &&
            ($snapshot['organization_approval'] ?? true) === false &&
            ($snapshot['work_evidence'] ?? null) === 'self_reported_unverified',
            422,
            'The source estimate does not satisfy the personal-only evidence contract.',
        );
    }

    private function buildSnapshot(object $estimate): array
    {
        $estimateSnapshot = json_decode((string) $estimate->estimate_snapshot, true, 512, JSON_THROW_ON_ERROR);
        $limitations = array_values(array_unique([
            ...($estimateSnapshot['limitations'] ?? []),
            'personal_only_statement_is_not_organization_approved_payroll',
            'self_reported_inputs_are_not_independently_verified',
            'not_a_payment_instruction_or_proof_of_payment',
        ]));

        $totalAmount = (string) ($estimateSnapshot['total_amount'] ?? $estimate->total_amount);

        return [
            'kind' => 'personal_shift_pay_statement',
            'status' => 'issued',
            'document_type' => 'personal_only',
            'not_payroll_statement' => true,
            'organization_approval' => false,
            'work_evidence' => 'self_reported_unverified',
            'source_estimate_id' => $estimate->id,
            'source_estimate_created_at' => $estimate->created_at,
            'period_start' => $estimate->period_start,
            'period_end' => $estimate->period_end,
            'currency_code' => $estimate->currency_code,
            'total_amount' => $totalAmount,
            'line_count' => (int) $estimate->line_count,
            'estimate_snapshot' => $estimateSnapshot,
            'limitations' => $limitations,
        ];
    }

    private function statementResponse(object $row): array
    {
        $snapshot = json_decode((string) $row->statement_snapshot, true, 512, JSON_THROW_ON_ERROR);

        return [
            'id' => $row->id,
            'estimate_id' => $row->estimate_id,
            'profile_id' => $row->profile_id,
            'period_start' => $row->period_start,
            'period_end' => $row->period_end,
            'version' => (int) $row->version,
            'supersedes_statement_id' => $row->supersedes_statement_id,
            'correction_reason' => $row->correction_reason,
            'status' => $row->status,
            'currency_code' => $row->currency_code,
            'total_amount' => (string) ($snapshot['total_amount'] ?? $row->total_amount),
            'line_count' => (int) $row->line_count,
            'snapshot' => $snapshot,
            'issued_at' => $row->issued_at,
        ];
    }

    private function idempotencyKey(Request $request): string
    {
        $key = (string) $request->header('Idempotency-Key', '');
        if ($key === '' || strlen($key) > 128) {
            abort(422, 'Idempotency-Key must contain 1–128 characters.');
        }

        return $key;
    }

    private function assertSameRequest(object $existing, string $requestHash): void
    {
        if (! hash_equals((string) $existing->request_hash, $requestHash)) {
            throw new ConflictHttpException('Idempotency key was already used for a different personal statement request.');
        }
    }

    private function requestHash(array $payload): string
    {
        return hash('sha256', json_encode($payload, JSON_THROW_ON_ERROR));
    }
}
