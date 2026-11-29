<?php

namespace App\Services\ShiftPay;

use DateTimeImmutable;
use Throwable;

/**
 * Resolves a transferred shift against the immutable identity of an assignment
 * in the versioned canonical roster payload.
 *
 * This is deliberately a fail-closed primitive. It does not calculate money
 * and it does not treat client-provided fields as proof by themselves.
 */
final class ShiftPayFulfillmentScheduleMatcher
{
    /**
     * Resolve a persisted transfer to exactly one canonical source assignment.
     *
     * Returns a matched assignment identity or a fail-closed rejection reason.
     */
    public function resolve(
        array $canonicalPayload,
        string $expectedScheduleId,
        array $transfer,
        string $rosterTimezone,
    ): array
    {
        $schedule = $canonicalPayload['schedule'] ?? null;
        if (($canonicalPayload['format'] ?? null) !== 'shift-tools.canonical-schedule' ||
            ($canonicalPayload['version'] ?? null) !== 1 ||
            ! is_array($schedule) ||
            ! is_array($schedule['months'] ?? null) ||
            ! is_array($schedule['shiftTypes'] ?? null) ||
            ! is_array($schedule['employees'] ?? null)) {
            return $this->reject('unsupported_schedule_payload');
        }

        if (! is_string($expectedScheduleId) || $expectedScheduleId === '' ||
            ($schedule['id'] ?? null) !== $expectedScheduleId) {
            return $this->reject('schedule_identity_mismatch');
        }

        $shiftId = $transfer['shift_id'] ?? null;
        $shiftTypeId = $transfer['shift_type_id'] ?? null;
        $fromEmployeeId = $transfer['from_employee_id'] ?? null;
        $shiftCode = $transfer['shift_code'] ?? null;
        if (! is_string($shiftId) || preg_match('/^[a-f0-9]{64}$/', $shiftId) !== 1 ||
            ! is_string($shiftTypeId) || trim($shiftTypeId) === '' ||
            ! is_string($fromEmployeeId) || trim($fromEmployeeId) === '' ||
            ! is_string($shiftCode) || trim($shiftCode) === '') {
            return $this->reject('transfer_identity_incomplete');
        }

        $startsAt = $transfer['starts_at'] ?? null;
        $endsAt = $transfer['ends_at'] ?? null;
        $timestampPattern = '/^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]+)?(?:Z|[+-][0-9]{2}:[0-9]{2})?$/';
        if (! is_string($startsAt) || ! is_string($endsAt) ||
            preg_match($timestampPattern, $startsAt) !== 1 ||
            preg_match($timestampPattern, $endsAt) !== 1) {
            return $this->reject('transfer_time_invalid');
        }
        try {
            $start = new DateTimeImmutable($startsAt);
            $end = new DateTimeImmutable($endsAt);
        } catch (Throwable) {
            return $this->reject('transfer_time_invalid');
        }
        if ($end <= $start) {
            return $this->reject('transfer_time_invalid');
        }

        try {
            $timezone = new \\DateTimeZone($rosterTimezone);
        } catch (\\Throwable) {
            return $this->reject('roster_timezone_invalid');
        }

        $localStart = $start->setTimezone($timezone);
        $localEnd = $end->setTimezone($timezone);
        $matches = [];
        foreach (($schedule['months'] ?? []) as $month) {
            if (! is_array($month) || ! is_array($month['days'] ?? null)) {
                continue;
            }
            $monthValue = $month['month'] ?? null;
            if (! is_string($monthValue) ||
                preg_match('/^([0-9]{4}-[0-9]{2})-[0-9]{2}/', $monthValue, $monthMatch) !== 1) {
                continue;
            }
            foreach ($month['days'] as $day) {
                if (! is_array($day)) {
                    continue;
                }
                $dateValue = $day['date'] ?? null;
                if (! is_string($dateValue) ||
                    preg_match('/^([0-9]{4}-[0-9]{2}-[0-9]{2})/', $dateValue, $dateMatch) !== 1) {
                    continue;
                }
                $date = $dateMatch[1];
                if (! $this->isValidDate($date) || substr($date, 0, 7) !== $monthMatch[1] ||
                    ! is_array($day['assignments'] ?? null)) {
                    continue;
                }

                foreach ($day['assignments'] as $assignment) {
                    if (! is_array($assignment)) {
                        continue;
                    }
                    $employee = $assignment['employeeId'] ?? null;
                    $shift = $assignment['shiftTypeId'] ?? null;
                    if (! is_string($shift) || $shift !== $shiftTypeId ||
                        ! is_array($employee) && ! is_string($employee)) {
                        continue;
                    }
                    if (! $this->matchesEmployee($schedule, $employee, $fromEmployeeId)) {
                        continue;
                    }

                    $identity = hash('sha256', implode('|', [
                        $expectedScheduleId,
                        $date,
                        $fromEmployeeId,
                        $shiftTypeId,
                    ]));
                    if (! hash_equals($identity, $shiftId)) {
                        continue;
                    }

                    $shiftDefinition = $this->findShift($schedule, $shiftTypeId);
                    if ($shiftDefinition === null ||
                        ($shiftDefinition['code'] ?? null) !== $shiftCode) {
                        continue;
                    }
                    $assignmentLocation = $assignment['location'] ?? null;
                    $transferLocation = $transfer['location'] ?? null;
                    if (($assignmentLocation !== null && ! is_string($assignmentLocation)) ||
                        ($transferLocation !== null && ! is_string($transferLocation)) ||
                        $assignmentLocation !== $transferLocation) {
                        continue;
                    }
                    if (! $this->timeRangeMatches($shiftDefinition, $date, $localStart, $localEnd, $timezone)) {
                        continue;
                    }

                    $matches[] = [
                        'date' => $date,
                        'shift_type_id' => $shiftTypeId,
                        'employee_id' => $fromEmployeeId,
                        'location' => is_string($assignmentLocation) ? $assignmentLocation : null,
                    ];
                }
            }
        }

        if (count($matches) !== 1) {
            return $this->reject($matches === [] ? 'source_assignment_not_found' : 'source_assignment_ambiguous');
        }

        return ['status' => 'matched', ...$matches[0]];
    }

    private function matchesEmployee(array $schedule, mixed $employeeId, string $expected): bool
    {
        if (! is_string($employeeId)) {
            return false;
        }
        if ($employeeId === $expected) {
            return true;
        }
        $matches = [];
        foreach ($schedule['employees'] as $employee) {
            if (! is_array($employee) || ($employee['id'] ?? null) !== $employeeId) {
                continue;
            }
            $fullName = trim((string) ($employee['firstName'] ?? '').' '.(string) ($employee['lastName'] ?? ''));
            $nickname = trim((string) ($employee['nickname'] ?? ''));
            $displayName = $nickname === '' ? $fullName : $fullName.' ('.$nickname.')';
            $matches[] = in_array($expected, [
                $employee['id'] ?? null,
                $employee['employeeCode'] ?? null,
                $displayName,
            ], true);
        }

        return count($matches) === 1 && $matches[0];
    }

    private function findShift(array $schedule, string $shiftTypeId): ?array
    {
        $matches = [];
        foreach ($schedule['shiftTypes'] as $shift) {
            if (is_array($shift) && ($shift['id'] ?? null) === $shiftTypeId) {
                $matches[] = $shift;
            }
        }

        return count($matches) === 1 ? $matches[0] : null;
    }

    private function timeRangeMatches(
        array $shift,
        string $rosterDate,
        DateTimeImmutable $actualStart,
        DateTimeImmutable $actualEnd,
        \\DateTimeZone $timezone,
    ): bool {
        $startTime = $shift['startTimeMicroseconds'] ?? null;
        $endTime = $shift['endTimeMicroseconds'] ?? null;
        if (! is_int($startTime) || ! is_int($endTime) ||
            $startTime < 0 || $startTime >= 86_400_000_000 ||
            $endTime < 0 || $endTime >= 86_400_000_000) {
            return false;
        }

        $expectedStart = $this->rosterTime($rosterDate, $startTime, $timezone);
        $expectedEnd = $this->rosterTime($rosterDate, $endTime, $timezone);
        if ($expectedStart === null || $expectedEnd === null) {
            return false;
        }
        if ($expectedEnd <= $expectedStart) {
            $expectedEnd = $expectedEnd->modify('+1 day');
        }

        return $this->sameInstant($expectedStart, $actualStart) &&
            $this->sameInstant($expectedEnd, $actualEnd);
    }

    private function rosterTime(string $date, int $microseconds, \\DateTimeZone $timezone): ?DateTimeImmutable {
        $hours = intdiv($microseconds, 3_600_000_000);
        $minutes = intdiv($microseconds % 3_600_000_000, 60_000_000);
        $seconds = intdiv($microseconds % 60_000_000, 1_000_000);
        $fraction = $microseconds % 1_000_000;
        $value = sprintf('%s %02d:%02d:%02d.%06d', $date, $hours, $minutes, $seconds, $fraction);
        $parsed = DateTimeImmutable::createFromFormat('!Y-m-d H:i:s.u', $value, $timezone);

        return $parsed !== false && $parsed->format('Y-m-d H:i:s.u') === $value ? $parsed : null;
    }

    private function sameInstant(DateTimeImmutable $left, DateTimeImmutable $right): bool {
        return $left->getTimestamp() === $right->getTimestamp() &&
            $left->format('u') === $right->format('u');
    }

    private function durationMatches(array $shift, DateTimeImmutable $start, DateTimeImmutable $end): bool
    {
        $startTime = $shift['startTimeMicroseconds'] ?? null;
        $endTime = $shift['endTimeMicroseconds'] ?? null;
        if (! is_int($startTime) || ! is_int($endTime) ||
            $startTime < 0 || $startTime >= 86_400_000_000 ||
            $endTime < 0 || $endTime >= 86_400_000_000) {
            return false;
        }

        $expected = $endTime - $startTime;
        if ($expected <= 0) {
            $expected += 86_400_000_000;
        }
        $actual = ($end->getTimestamp() - $start->getTimestamp()) * 1_000_000
            + ((int) $end->format('u') - (int) $start->format('u'));

        return $actual === $expected;
    }

    private function isValidDate(string $date): bool
    {
        $parsed = DateTimeImmutable::createFromFormat('!Y-m-d', $date);

        return $parsed !== false && $parsed->format('Y-m-d') === $date;
    }

    private function reject(string $reason): array
    {
        return ['status' => 'rejected', 'reason' => $reason];
    }
}
