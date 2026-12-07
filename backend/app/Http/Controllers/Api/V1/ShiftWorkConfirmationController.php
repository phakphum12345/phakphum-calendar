<?php

namespace App\Http\Controllers\Api\V1;

use App\Services\ShiftPay\ShiftPayAssignmentScheduleMatcher;
use DateTimeImmutable;
use DateTimeZone;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ShiftWorkConfirmationController
{
    public function __construct(
        private readonly ShiftPayAssignmentScheduleMatcher $matcher,
    ) {}

    public function linkSchedule(Request $request, string $organizationId, string $scheduleId): JsonResponse
    {
        $this->requireManager($request, $organizationId);
        $record = DB::table('schedule_records')
            ->where('owner_user_id', $request->user()->id)
            ->where('schedule_id', $scheduleId)
            ->where('state', 'live')
            ->first();
        abort_unless($record !== null, 404, 'A live Schedule owned by this manager is required.');

        $result = DB::transaction(function () use ($request, $organizationId, $scheduleId): array {
            DB::table('organizations')->where('id', $organizationId)->lockForUpdate()->first();
            $this->requireManager($request, $organizationId);
            $current = DB::table('schedule_records')
                ->where('owner_user_id', $request->user()->id)
                ->where('schedule_id', $scheduleId)
                ->where('state', 'live')
                ->lockForUpdate()
                ->first();
            abort_unless($current !== null, 404, 'A live Schedule owned by this manager is required.');

            $payload = $this->decodeSchedule($current->schedule_payload);
            abort_unless(
                is_array($payload) &&
                ($payload['format'] ?? null) === 'shift-tools.canonical-schedule' &&
                ($payload['version'] ?? null) === 1 &&
                ($payload['schedule']['id'] ?? null) === $scheduleId,
                422,
                'The Schedule payload is not a supported canonical roster.',
            );

            $existing = DB::table('organization_schedule_links')
                ->where('organization_id', $organizationId)
                ->where('schedule_id', $scheduleId)
                ->lockForUpdate()
                ->first();
            $created = $existing === null;
            $values = [
                'schedule_owner_user_id' => $request->user()->id,
                'schedule_generation' => $current->generation,
                'schedule_fingerprint' => $current->fingerprint,
                'linked_by_user_id' => $request->user()->id,
                'updated_at' => now(),
            ];
            if ($created) {
                $values['id'] = (string) Str::uuid();
                $values['organization_id'] = $organizationId;
                $values['schedule_id'] = $scheduleId;
                $values['created_at'] = now();
                DB::table('organization_schedule_links')->insert($values);
            } else {
                abort_unless(
                    (string) $existing->schedule_owner_user_id === (string) $request->user()->id,
                    409,
                    'This Schedule is already linked by a different owner.',
                );
                DB::table('organization_schedule_links')
                    ->where('id', $existing->id)
                    ->update($values);
            }

            return [
                'link' => DB::table('organization_schedule_links')
                    ->where('organization_id', $organizationId)
                    ->where('schedule_id', $scheduleId)
                    ->first(),
                'created' => $created,
            ];
        }, 3);
        $link = $result['link'];

        return response()->json(['data' => [
            'organization_id' => $link->organization_id,
            'schedule_id' => $link->schedule_id,
            'schedule_generation' => (int) $link->schedule_generation,
            'schedule_fingerprint' => $link->schedule_fingerprint,
        ]], $result['created'] ? 201 : 200);
    }

    public function index(Request $request, string $organizationId): JsonResponse
    {
        $this->requireManager($request, $organizationId);
        $validated = $request->validate([
            'status' => ['sometimes', 'in:pending,approved,rejected'],
            'employee_id' => ['sometimes', 'string', 'max:128'],
            'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $query = DB::table('shift_work_confirmations')
            ->where('organization_id', $organizationId);
        if (isset($validated['status'])) {
            $query->where('status', $validated['status']);
        }
        if (isset($validated['employee_id'])) {
            $query->where('employee_id', $validated['employee_id']);
        }
        $rows = $query->orderByDesc('submitted_at')
            ->orderByDesc('id')
            ->limit((int) ($validated['limit'] ?? 50))
            ->get();

        return response()->json([
            'data' => $rows->map(fn (object $row): array => $this->confirmationResponse($row))->all(),
        ]);
    }

    public function store(Request $request, string $organizationId): JsonResponse
    {
        $validated = $request->validate([
            'schedule_id' => ['required', 'string', 'max:128'],
            'date' => ['required', 'date_format:Y-m-d'],
            'shift_type_id' => ['required', 'string', 'max:128'],
            'location' => ['nullable', 'string', 'max:120'],
            'actual_hours' => ['sometimes', 'nullable', 'numeric', 'gt:0', 'lte:24', 'decimal:0,2'],
            'workday_units' => ['sometimes', 'nullable', 'numeric', 'gt:0', 'lte:1', 'decimal:0,2'],
            'task_description' => ['sometimes', 'nullable', 'string', 'max:255'],
            'task_units' => ['sometimes', 'nullable', 'numeric', 'gt:0', 'lte:10000', 'decimal:0,2'],
        ]);
        $idempotencyKey = (string) $request->header('Idempotency-Key', '');
        if ($idempotencyKey === '' || strlen($idempotencyKey) > 128) {
            return response()->json(['error' => [
                'code' => 'idempotency_key_required',
                'message' => 'Idempotency-Key must contain 1–128 characters.',
            ]], 422);
        }

        $member = $this->requireMembership($request, $organizationId);
        $organization = DB::table('organizations')->where('id', $organizationId)->first();
        abort_unless($organization !== null, 404, 'Organization not found.');
        if (! is_string($organization->roster_timezone) || trim($organization->roster_timezone) === '') {
            return response()->json(['error' => [
                'code' => 'roster_timezone_required',
                'message' => 'Configure the organization roster timezone before confirming worked shifts.',
            ]], 422);
        }

        $taskDescription = isset($validated['task_description'])
            ? trim($validated['task_description'])
            : null;
        if ($taskDescription === '') {
            $taskDescription = null;
        }
        $taskUnits = $validated['task_units'] ?? null;
        $hasTaskDescription = $taskDescription !== null;
        $hasTaskUnits = $taskUnits !== null;
        abort_unless(
            $hasTaskDescription === $hasTaskUnits,
            422,
            'Task description and reported task units must be submitted together.',
        );
        $effectiveCompensationProfile = DB::table('employee_compensation_profiles')
            ->where('organization_id', $organizationId)
            ->where('employee_id', $member->employee_id)
            ->whereDate('effective_from', '<=', $validated['date'])
            ->where(function ($query) use ($validated): void {
                $query->whereNull('effective_to')->orWhereDate('effective_to', '>=', $validated['date']);
            })
            ->orderByDesc('effective_from')
            ->orderByDesc('version')
            ->orderByDesc('created_at')
            ->first();
        abort_unless(
            $effectiveCompensationProfile === null ||
            $effectiveCompensationProfile->compensation_basis !== 'per_task' ||
            ($hasTaskDescription && $hasTaskUnits),
            422,
            'The effective per-task compensation profile requires a task description and reported task units.',
        );

        $link = DB::table('organization_schedule_links')
            ->where('organization_id', $organizationId)
            ->where('schedule_id', $validated['schedule_id'])
            ->first();
        abort_unless($link !== null, 404, 'The Schedule is not linked to this organization.');

        $scheduleRecord = DB::table('schedule_records')
            ->where('owner_user_id', $link->schedule_owner_user_id)
            ->where('schedule_id', $link->schedule_id)
            ->where('state', 'live')
            ->first();
        abort_unless($scheduleRecord !== null, 404, 'The linked Schedule is no longer available.');
        if ((int) $scheduleRecord->generation !== (int) $link->schedule_generation ||
            ! hash_equals((string) $scheduleRecord->fingerprint, (string) $link->schedule_fingerprint)) {
            return response()->json(['error' => [
                'code' => 'schedule_link_stale',
                'message' => 'The roster changed after it was linked. A manager must review and relink it.',
            ]], 409);
        }

        $payload = $this->decodeSchedule($scheduleRecord->schedule_payload);
        if (! is_array($payload)) {
            return response()->json(['error' => [
                'code' => 'schedule_payload_unavailable',
                'message' => 'The canonical Schedule could not be decoded.',
            ]], 409);
        }
        $assignment = $this->matcher->resolve(
            $payload,
            $validated['schedule_id'],
            $validated['date'],
            (string) $member->employee_id,
            $validated['shift_type_id'],
            $validated['location'] ?? null,
        );
        if (($assignment['status'] ?? null) !== 'matched') {
            return response()->json(['error' => [
                'code' => 'assignment_not_confirmable',
                'reason' => $assignment['reason'] ?? 'assignment_unresolved',
                'message' => 'The employee, date, shift and location must match exactly one canonical roster assignment.',
            ]], 422);
        }

        $scheduledEnd = $this->scheduledEnd(
            $validated['date'],
            $assignment['start_time_microseconds'],
            $assignment['end_time_microseconds'],
            $organization->roster_timezone,
        );
        if ($scheduledEnd === null) {
            return response()->json(['error' => [
                'code' => 'roster_shift_time_invalid',
                'message' => 'The canonical shift does not contain valid time boundaries.',
            ]], 422);
        }
        if (new DateTimeImmutable('now', new DateTimeZone($organization->roster_timezone)) < $scheduledEnd) {
            return response()->json(['error' => [
                'code' => 'shift_not_ended',
                'message' => 'A shift can only be submitted for confirmation after its scheduled end time.',
            ]], 422);
        }

        $requestHash = hash('sha256', json_encode([
            'organization_id' => $organizationId,
            'schedule_id' => $validated['schedule_id'],
            'schedule_generation' => (int) $scheduleRecord->generation,
            'schedule_fingerprint' => $scheduleRecord->fingerprint,
            'assignment_id' => $assignment['assignment_id'],
            'employee_id' => $member->employee_id,
            'location' => $validated['location'] ?? null,
            'actual_hours' => $validated['actual_hours'] ?? null,
            'workday_units' => $validated['workday_units'] ?? null,
            'task_description' => $taskDescription,
            'task_units' => $taskUnits,
        ], JSON_THROW_ON_ERROR));

        try {
            $result = DB::transaction(function () use (
                $request,
                $organizationId,
                $validated,
                $taskDescription,
                $taskUnits,
                $member,
                $scheduleRecord,
                $organization,
                $assignment,
                $scheduledEnd,
                $idempotencyKey,
                $requestHash,
            ): array {
                DB::table('organizations')->where('id', $organizationId)->lockForUpdate()->first();
                $currentMember = $this->requireMembership($request, $organizationId);
                abort_unless(
                    (string) $currentMember->employee_id === (string) $member->employee_id,
                    409,
                    'The employee membership changed during confirmation.',
                );

                $existing = DB::table('shift_work_confirmations')
                    ->where('organization_id', $organizationId)
                    ->where('submitted_by_user_id', $request->user()->id)
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();
                if ($existing !== null) {
                    if (! hash_equals($existing->request_hash, $requestHash)) {
                        throw new ConflictHttpException('Idempotency key was already used for a different work confirmation.');
                    }

                    return ['row' => $existing, 'created' => false];
                }

                $currentOrganization = DB::table('organizations')
                    ->where('id', $organizationId)
                    ->first();
                abort_unless(
                    $currentOrganization !== null &&
                    $currentOrganization->roster_timezone === $organization->roster_timezone,
                    409,
                    'The organization roster timezone changed during confirmation.',
                );
                $currentLink = DB::table('organization_schedule_links')
                    ->where('organization_id', $organizationId)
                    ->where('schedule_id', $validated['schedule_id'])
                    ->lockForUpdate()
                    ->first();
                $currentSchedule = DB::table('schedule_records')
                    ->where('owner_user_id', $scheduleRecord->owner_user_id)
                    ->where('schedule_id', $validated['schedule_id'])
                    ->where('state', 'live')
                    ->lockForUpdate()
                    ->first();
                abort_unless(
                    $currentLink !== null && $currentSchedule !== null &&
                    (int) $currentSchedule->generation === (int) $scheduleRecord->generation &&
                    hash_equals((string) $currentSchedule->fingerprint, (string) $scheduleRecord->fingerprint) &&
                    (int) $currentLink->schedule_generation === (int) $scheduleRecord->generation &&
                    hash_equals((string) $currentLink->schedule_fingerprint, (string) $scheduleRecord->fingerprint),
                    409,
                    'The linked Schedule changed during confirmation. Refresh and retry.',
                );

                $active = DB::table('shift_work_confirmations')
                    ->where('organization_id', $organizationId)
                    ->where('schedule_id', $validated['schedule_id'])
                    ->where('assignment_id', $assignment['assignment_id'])
                    ->whereIn('status', ['pending', 'approved'])
                    ->lockForUpdate()
                    ->first();
                if ($active !== null) {
                    throw new ConflictHttpException('This assignment already has a pending or approved work confirmation.');
                }

                $id = (string) Str::uuid();
                $timestamp = now();
                DB::table('shift_work_confirmations')->insert([
                    'id' => $id,
                    'organization_id' => $organizationId,
                    'schedule_owner_user_id' => $scheduleRecord->owner_user_id,
                    'schedule_id' => $validated['schedule_id'],
                    'schedule_generation' => $scheduleRecord->generation,
                    'schedule_fingerprint' => $scheduleRecord->fingerprint,
                    'assignment_id' => $assignment['assignment_id'],
                    'roster_date' => $validated['date'],
                    'employee_id' => $member->employee_id,
                    'shift_type_id' => $assignment['shift_type_id'],
                    'shift_code' => $assignment['shift_code'],
                    'location' => $assignment['location'],
                    'actual_hours' => $validated['actual_hours'] ?? null,
                    'workday_units' => $validated['workday_units'] ?? null,
                    'task_description' => $taskDescription,
                    'task_units' => $taskUnits,
                    'status' => 'pending',
                    'submitted_by_user_id' => $request->user()->id,
                    'submitted_at' => $timestamp,
                    'scheduled_end_at' => $scheduledEnd->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s'),
                    'idempotency_key' => $idempotencyKey,
                    'request_hash' => $requestHash,
                    'created_at' => $timestamp,
                    'updated_at' => $timestamp,
                ]);
                $this->recordEvent($organizationId, $id, $request->user()->id, 'submitted', null, 'pending', null, [
                    'schedule_generation' => (int) $scheduleRecord->generation,
                    'schedule_fingerprint' => $scheduleRecord->fingerprint,
                    'actual_hours' => $validated['actual_hours'] ?? null,
                    'workday_units' => $validated['workday_units'] ?? null,
                ]);

                return [
                    'row' => DB::table('shift_work_confirmations')->where('id', $id)->first(),
                    'created' => true,
                ];
            }, 3);
        } catch (QueryException $exception) {
            $existing = DB::table('shift_work_confirmations')
                ->where('organization_id', $organizationId)
                ->where('submitted_by_user_id', $request->user()->id)
                ->where('idempotency_key', $idempotencyKey)
                ->first();
            if ($existing !== null && hash_equals($existing->request_hash, $requestHash)) {
                return response()->json(['data' => $this->confirmationResponse($existing)]);
            }
            throw $exception;
        }

        return response()->json(
            ['data' => $this->confirmationResponse($result['row'])],
            $result['created'] ? 201 : 200,
        );
    }

    public function approve(Request $request, string $organizationId, string $confirmationId): JsonResponse
    {
        return $this->review($request, $organizationId, $confirmationId, 'approved');
    }

    public function reject(Request $request, string $organizationId, string $confirmationId): JsonResponse
    {
        return $this->review($request, $organizationId, $confirmationId, 'rejected');
    }

    private function review(
        Request $request,
        string $organizationId,
        string $confirmationId,
        string $decision,
    ): JsonResponse {
        $validated = $request->validate([
            'reason' => [$decision === 'rejected' ? 'required' : 'sometimes', 'string', 'min:1', 'max:1000'],
            'accepted_task_units' => [$decision === 'approved' ? 'sometimes' : 'prohibited', 'nullable', 'numeric', 'gt:0', 'lte:10000', 'decimal:0,2'],
        ]);
        $reason = isset($validated['reason']) ? trim($validated['reason']) : null;
        abort_if($decision === 'rejected' && ($reason === null || $reason === ''), 422, 'A rejection reason is required.');

        $row = DB::transaction(function () use (
            $request,
            $organizationId,
            $confirmationId,
            $decision,
            $reason,
            $validated,
        ): object {
            DB::table('organizations')->where('id', $organizationId)->lockForUpdate()->first();
            $this->requireManager($request, $organizationId);
            $confirmation = DB::table('shift_work_confirmations')
                ->where('organization_id', $organizationId)
                ->where('id', $confirmationId)
                ->lockForUpdate()
                ->first();
            abort_unless($confirmation !== null, 404, 'Work confirmation not found.');
            abort_unless($confirmation->status === 'pending', 409, 'Only pending work confirmations can be reviewed.');
            abort_unless(
                (string) $confirmation->submitted_by_user_id !== (string) $request->user()->id,
                409,
                'Independent review is required; the submitter cannot approve or reject their own confirmation.',
            );

            $link = DB::table('organization_schedule_links')
                ->where('organization_id', $organizationId)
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
                (int) $schedule->generation === (int) $confirmation->schedule_generation &&
                hash_equals((string) $schedule->fingerprint, (string) $confirmation->schedule_fingerprint) &&
                (int) $link->schedule_generation === (int) $confirmation->schedule_generation &&
                hash_equals((string) $link->schedule_fingerprint, (string) $confirmation->schedule_fingerprint),
                409,
                'The source Schedule changed after submission. Relink and submit a new confirmation.',
            );

            $acceptedTaskUnits = null;
            if ($decision === 'approved') {
                $profile = DB::table('employee_compensation_profiles')
                    ->where('organization_id', $organizationId)
                    ->where('employee_id', $confirmation->employee_id)
                    ->whereDate('effective_from', '<=', $confirmation->roster_date)
                    ->where(function ($query) use ($confirmation): void {
                        $query->whereNull('effective_to')->orWhereDate('effective_to', '>=', $confirmation->roster_date);
                    })
                    ->orderByDesc('effective_from')
                    ->orderByDesc('version')
                    ->lockForUpdate()
                    ->first();
                $requiresTaskEvidence = $profile !== null && $profile->compensation_basis === 'per_task';
                if ($requiresTaskEvidence || $confirmation->task_units !== null) {
                    $acceptedTaskUnits = $validated['accepted_task_units'] ?? null;
                    abort_unless(
                        $confirmation->task_units !== null &&
                        is_string($confirmation->task_description) && trim($confirmation->task_description) !== '' &&
                        $acceptedTaskUnits !== null,
                        422,
                        'Task-based pay requires a task description, employee-reported units, and manager-accepted units.',
                    );
                    $reportedHundredths = $this->taskUnitsHundredths((string) $confirmation->task_units);
                    $acceptedHundredths = $this->taskUnitsHundredths((string) $acceptedTaskUnits);
                    abort_unless($acceptedHundredths <= $reportedHundredths, 422, 'Accepted task units cannot exceed employee-reported task units.');
                }
            }

            $timestamp = now();
            DB::table('shift_work_confirmations')
                ->where('id', $confirmationId)
                ->update([
                    'status' => $decision,
                    'accepted_task_units' => $acceptedTaskUnits,
                    'reviewed_by_user_id' => $request->user()->id,
                    'reviewed_at' => $timestamp,
                    'review_reason' => $reason,
                    'updated_at' => $timestamp,
                ]);
            $this->recordEvent(
                $organizationId,
                $confirmationId,
                $request->user()->id,
                $decision,
                'pending',
                $decision,
                $reason,
                $acceptedTaskUnits === null ? null : ['accepted_task_units' => number_format((float) $acceptedTaskUnits, 2, '.', '')],
            );

            return DB::table('shift_work_confirmations')->where('id', $confirmationId)->first();
        }, 3);

        return response()->json(['data' => $this->confirmationResponse($row)]);
    }

    private function requireMembership(Request $request, string $organizationId): object
    {
        $membership = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $request->user()->id)
            ->where('status', 'active')
            ->lockForUpdate()
            ->first();
        abort_unless($membership !== null, 403, 'Active organization membership is required.');

        return $membership;
    }

    private function requireManager(Request $request, string $organizationId): object
    {
        $membership = $this->requireMembership($request, $organizationId);
        abort_unless(in_array($membership->role, ['owner', 'admin'], true), 403, 'Organization owner or admin role is required.');

        return $membership;
    }

    private function decodeSchedule(?string $stored): ?array
    {
        if ($stored === null) {
            return null;
        }
        try {
            $payload = str_starts_with($stored, 'enc:v1:')
                ? Crypt::decryptString(substr($stored, strlen('enc:v1:')))
                : $stored;
            $decoded = json_decode($payload, true, 512, JSON_THROW_ON_ERROR);
        } catch (\Throwable) {
            return null;
        }

        return is_array($decoded) ? $decoded : null;
    }

    private function scheduledEnd(
        string $date,
        mixed $startMicroseconds,
        mixed $endMicroseconds,
        string $timezone,
    ): ?DateTimeImmutable {
        if (! is_int($startMicroseconds) || ! is_int($endMicroseconds) ||
            $startMicroseconds < 0 || $startMicroseconds >= 86_400_000_000 ||
            $endMicroseconds < 0 || $endMicroseconds >= 86_400_000_000) {
            return null;
        }
        try {
            $zone = new DateTimeZone($timezone);
        } catch (\Throwable) {
            return null;
        }
        $start = $this->rosterInstant($date, $startMicroseconds, $zone);
        $end = $this->rosterInstant($date, $endMicroseconds, $zone);
        if ($start === null || $end === null) {
            return null;
        }
        if ($end <= $start) {
            $end = $end->modify('+1 day');
        }

        return $end;
    }

    private function rosterInstant(string $date, int $microseconds, DateTimeZone $timezone): ?DateTimeImmutable
    {
        $hours = intdiv($microseconds, 3_600_000_000);
        $minutes = intdiv($microseconds % 3_600_000_000, 60_000_000);
        $seconds = intdiv($microseconds % 60_000_000, 1_000_000);
        $fraction = $microseconds % 1_000_000;
        $value = sprintf('%s %02d:%02d:%02d.%06d', $date, $hours, $minutes, $seconds, $fraction);
        $parsed = DateTimeImmutable::createFromFormat('!Y-m-d H:i:s.u', $value, $timezone);

        return $parsed !== false && $parsed->format('Y-m-d H:i:s.u') === $value ? $parsed : null;
    }

    private function recordEvent(
        string $organizationId,
        string $confirmationId,
        int|string $actorUserId,
        string $eventType,
        ?string $fromStatus,
        string $toStatus,
        ?string $reason,
        ?array $eventData = null,
    ): void {
        DB::table('shift_work_confirmation_events')->insert([
            'id' => (string) Str::uuid(),
            'organization_id' => $organizationId,
            'confirmation_id' => $confirmationId,
            'actor_user_id' => $actorUserId,
            'event_type' => $eventType,
            'from_status' => $fromStatus,
            'to_status' => $toStatus,
            'reason' => $reason,
            'event_data' => $eventData === null ? null : json_encode($eventData, JSON_THROW_ON_ERROR),
            'created_at' => now(),
        ]);
    }

    private function utcTimestamp(?string $value): ?string
    {
        if ($value === null) {
            return null;
        }

        return (new DateTimeImmutable($value, new DateTimeZone('UTC')))
            ->format('Y-m-d\\TH:i:s.u\\Z');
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

    private function confirmationResponse(object $row): array
    {
        return [
            'id' => $row->id,
            'organization_id' => $row->organization_id,
            'schedule_id' => $row->schedule_id,
            'schedule_generation' => (int) $row->schedule_generation,
            'schedule_fingerprint' => $row->schedule_fingerprint,
            'assignment_id' => $row->assignment_id,
            'date' => $row->roster_date,
            'employee_id' => $row->employee_id,
            'shift_type_id' => $row->shift_type_id,
            'shift_code' => $row->shift_code,
            'location' => $row->location,
            'actual_hours' => $row->actual_hours === null ? null : number_format((float) $row->actual_hours, 2, '.', ''),
            'workday_units' => $row->workday_units === null ? null : number_format((float) $row->workday_units, 2, '.', ''),
            'task_description' => $row->task_description,
            'task_units' => $row->task_units === null ? null : number_format((float) $row->task_units, 2, '.', ''),
            'accepted_task_units' => $row->accepted_task_units === null ? null : number_format((float) $row->accepted_task_units, 2, '.', ''),
            'status' => $row->status,
            'submitted_by_user_id' => (string) $row->submitted_by_user_id,
            'submitted_at' => $this->utcTimestamp($row->submitted_at),
            'scheduled_end_at' => $this->utcTimestamp($row->scheduled_end_at),
            'reviewed_by_user_id' => $row->reviewed_by_user_id === null ? null : (string) $row->reviewed_by_user_id,
            'reviewed_at' => $this->utcTimestamp($row->reviewed_at),
            'review_reason' => $row->review_reason,
        ];
    }
}
