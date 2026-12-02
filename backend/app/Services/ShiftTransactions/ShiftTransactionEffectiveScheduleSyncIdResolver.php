<?php

namespace App\Services\ShiftTransactions;

use App\Services\ShiftPay\ShiftPayFulfillmentScheduleMatcher;
use DateTimeImmutable;
use DateTimeZone;

/**
 * Derives the deterministic Calendar identity from the effective roster after
 * applying every approved transfer leg. Client-provided mapping IDs are never
 * used as input to this derivation.
 */
final class ShiftTransactionEffectiveScheduleSyncIdResolver
{
    public function __construct(
        private readonly ShiftPayFulfillmentScheduleMatcher $scheduleMatcher,
    ) {}

    /**
     * @param  array<int, array<string, mixed>>  $transfers
     * @return array{status: string, sync_id?: string, reason?: string}
     */
    public function resolve(
        array $canonicalPayload,
        string $scheduleId,
        array $transfers,
        string $targetTransferKey,
        string $timezone,
    ): array {
        $schedule = $canonicalPayload['schedule'] ?? null;
        if (! is_array($schedule) || ! is_array($schedule['months'] ?? null) ||
            ! is_array($schedule['employees'] ?? null) || ! is_array($schedule['shiftTypes'] ?? null)) {
            return $this->reject('unsupported_schedule_payload');
        }

        try {
            $zone = new DateTimeZone($timezone);
        } catch (\Throwable) {
            return $this->reject('roster_timezone_invalid');
        }

        $target = null;
        $resolved = [];
        foreach ($transfers as $transfer) {
            if (! is_array($transfer) || ! is_string($transfer['transfer_key'] ?? null)) {
                return $this->reject('transfer_identity_incomplete');
            }
            $source = $this->scheduleMatcher->resolve($canonicalPayload, $scheduleId, $transfer, $timezone);
            if (($source['status'] ?? null) !== 'matched') {
                return $this->reject('source_assignment_not_found');
            }

            $recipientId = $this->canonicalEmployeeId($schedule, $transfer['to_employee_id'] ?? null);
            if ($recipientId === null) {
                return $this->reject('recipient_employee_not_found_or_ambiguous');
            }
            $resolved[] = [
                'transfer' => $transfer,
                'source' => $source,
                'recipient_id' => $recipientId,
            ];
            if ($transfer['transfer_key'] === $targetTransferKey) {
                $target = end($resolved);
            }
        }

        if ($target === null || $resolved === []) {
            return $this->reject('target_transfer_not_found');
        }

        // Resolve all legs against the same immutable source snapshot first,
        // then apply them together. This supports exchange/return transactions
        // without allowing one leg to redefine another leg's source identity.
        foreach ($resolved as $item) {
            $date = $item['source']['date'];
            $fromId = $item['transfer']['from_employee_id'];
            $shiftTypeId = $item['source']['shift_type_id'];
            $changed = 0;
            foreach ($schedule['months'] as &$month) {
                if (! is_array($month['days'] ?? null)) {
                    continue;
                }
                foreach ($month['days'] as &$day) {
                    if (! is_string($day['date'] ?? null) ||
                        substr($day['date'], 0, 10) !== $date ||
                        ! is_array($day['assignments'] ?? null)) {
                        continue;
                    }
                    foreach ($day['assignments'] as &$assignment) {
                        if (! is_array($assignment) ||
                            ($assignment['shiftTypeId'] ?? null) !== $shiftTypeId ||
                            ! $this->employeeMatches($schedule, $assignment['employeeId'] ?? null, $fromId)) {
                            continue;
                        }
                        $assignment['employeeId'] = $item['recipient_id'];
                        $changed++;
                    }
                    unset($assignment);
                }
                unset($day);
            }
            unset($month);
            if ($changed !== 1) {
                return $this->reject('effective_source_assignment_not_unique');
            }
        }

        $targetDate = $target['source']['date'];
        $targetEmployee = $target['recipient_id'];
        $targetShift = $target['source']['shift_type_id'];
        $targetTransfer = $target['transfer'];
        // Transfer TIMESTAMP columns are stored as timezone-naive UTC values.
        // Explicit offsets still take precedence when legacy values include them.
        $utc = new DateTimeZone('UTC');
        $targetStart = (new DateTimeImmutable($targetTransfer['starts_at'], $utc))->setTimezone($zone);
        $targetEnd = (new DateTimeImmutable($targetTransfer['ends_at'], $utc))->setTimezone($zone);
        $occurrences = [];
        $matches = [];

        foreach ($schedule['months'] as $month) {
            foreach (($month['days'] ?? []) as $day) {
                if (! is_array($day) || ! is_array($day['assignments'] ?? null)) {
                    continue;
                }
                $date = substr((string) ($day['date'] ?? ''), 0, 10);
                if (! $this->validDate($date)) {
                    continue;
                }
                foreach ($day['assignments'] as $assignment) {
                    if (! is_array($assignment)) {
                        continue;
                    }
                    $employeeId = $assignment['employeeId'] ?? null;
                    $shiftId = $assignment['shiftTypeId'] ?? null;
                    if (! is_string($employeeId) || ! is_string($shiftId)) {
                        continue;
                    }
                    $identity = implode('|', [$scheduleId, $date, $employeeId, $shiftId]);
                    $occurrence = $occurrences[$identity] ?? 0;
                    $occurrences[$identity] = $occurrence + 1;

                    if ($date !== $targetDate || $employeeId !== $targetEmployee ||
                        $shiftId !== $targetShift) {
                        continue;
                    }
                    $definition = $this->findShift($schedule, $shiftId);
                    if ($definition === null || ($definition['code'] ?? null) !== ($targetTransfer['shift_code'] ?? null)) {
                        continue;
                    }
                    if (! $this->timeMatches($date, $definition, $targetStart, $targetEnd, $zone)) {
                        continue;
                    }
                    $digest = hash('sha256', $identity.'|'.$occurrence);
                    $matches[] = 'sce-'.substr($digest, 0, 32);
                }
            }
        }

        if (count($matches) !== 1) {
            return $this->reject($matches === [] ? 'recipient_assignment_not_found' : 'recipient_assignment_ambiguous');
        }

        return ['status' => 'matched', 'sync_id' => $matches[0]];
    }

    private function canonicalEmployeeId(array $schedule, mixed $expected): ?string
    {
        if (! is_string($expected) || trim($expected) === '') {
            return null;
        }
        $matches = [];
        foreach ($schedule['employees'] as $employee) {
            if (! is_array($employee) || ! is_string($employee['id'] ?? null)) {
                continue;
            }
            $fullName = trim((string) ($employee['firstName'] ?? '').' '.(string) ($employee['lastName'] ?? ''));
            $nickname = trim((string) ($employee['nickname'] ?? ''));
            $displayName = $nickname === '' ? $fullName : $fullName.' ('.$nickname.')';
            if (in_array($expected, [$employee['id'], $employee['employeeCode'] ?? null, $displayName], true)) {
                $matches[] = $employee['id'];
            }
        }

        return count($matches) === 1 ? $matches[0] : null;
    }

    private function employeeMatches(array $schedule, mixed $actual, string $expected): bool
    {
        if (! is_string($actual)) {
            return false;
        }
        if ($actual === $expected) {
            return true;
        }
        foreach ($schedule['employees'] as $employee) {
            if (! is_array($employee) || ($employee['id'] ?? null) !== $actual) {
                continue;
            }
            $fullName = trim((string) ($employee['firstName'] ?? '').' '.(string) ($employee['lastName'] ?? ''));
            $nickname = trim((string) ($employee['nickname'] ?? ''));
            $displayName = $nickname === '' ? $fullName : $fullName.' ('.$nickname.')';

            return in_array($expected, [$employee['id'], $employee['employeeCode'] ?? null, $displayName], true);
        }

        return false;
    }

    private function findShift(array $schedule, string $shiftId): ?array
    {
        $matches = array_values(array_filter(
            $schedule['shiftTypes'],
            fn ($shift): bool => is_array($shift) && ($shift['id'] ?? null) === $shiftId,
        ));

        return count($matches) === 1 ? $matches[0] : null;
    }

    private function timeMatches(
        string $date,
        array $shift,
        DateTimeImmutable $actualStart,
        DateTimeImmutable $actualEnd,
        DateTimeZone $zone,
    ): bool {
        $startValue = $shift['startTimeMicroseconds'] ?? null;
        $endValue = $shift['endTimeMicroseconds'] ?? null;
        if (! is_int($startValue) || ! is_int($endValue) ||
            $startValue < 0 || $startValue >= 86400000000 ||
            $endValue < 0 || $endValue >= 86400000000) {
            return false;
        }
        $start = $this->rosterTime($date, $startValue, $zone);
        $end = $this->rosterTime($date, $endValue, $zone);
        if ($start === null || $end === null) {
            return false;
        }
        if ($end <= $start) {
            $end = $end->modify('+1 day');
        }

        return $start->getTimestamp() === $actualStart->getTimestamp() &&
            $start->format('u') === $actualStart->format('u') &&
            $end->getTimestamp() === $actualEnd->getTimestamp() &&
            $end->format('u') === $actualEnd->format('u');
    }

    private function rosterTime(string $date, int $microseconds, DateTimeZone $zone): ?DateTimeImmutable
    {
        $hours = intdiv($microseconds, 3600000000);
        $minutes = intdiv($microseconds % 3600000000, 60000000);
        $seconds = intdiv($microseconds % 60000000, 1000000);
        $fraction = $microseconds % 1000000;
        $value = sprintf('%s %02d:%02d:%02d.%06d', $date, $hours, $minutes, $seconds, $fraction);
        $parsed = DateTimeImmutable::createFromFormat('!Y-m-d H:i:s.u', $value, $zone);

        return $parsed !== false && $parsed->format('Y-m-d H:i:s.u') === $value ? $parsed : null;
    }

    private function validDate(string $date): bool
    {
        $parsed = DateTimeImmutable::createFromFormat('!Y-m-d', $date);

        return $parsed !== false && $parsed->format('Y-m-d') === $date;
    }

    private function reject(string $reason): array
    {
        return ['status' => 'rejected', 'reason' => $reason];
    }
}
