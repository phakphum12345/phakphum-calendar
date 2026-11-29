<?php

namespace App\Services\ShiftPay;

/**
 * Resolves an ordinary roster assignment to one stable canonical identity.
 *
 * This matcher establishes assignment identity only. It is not proof that work
 * occurred, does not authorize a user, and must never make an assignment payable.
 */
final class ShiftPayAssignmentScheduleMatcher
{
    public function resolve(
        array $canonicalPayload,
        string $expectedScheduleId,
        string $date,
        string $employeeId,
        string $shiftTypeId,
        ?string $location,
    ): array {
        if (($canonicalPayload['format'] ?? null) !== 'shift-tools.canonical-schedule' ||
            ($canonicalPayload['version'] ?? null) !== 1 ||
            ! is_array($canonicalPayload['schedule'] ?? null) ||
            ! is_array($canonicalPayload['schedule']['months'] ?? null) ||
            ! is_array($canonicalPayload['schedule']['employees'] ?? null) ||
            ! is_array($canonicalPayload['schedule']['shiftTypes'] ?? null)) {
            return $this->reject('unsupported_schedule_payload');
        }

        $schedule = $canonicalPayload['schedule'];
        if ($expectedScheduleId === '' || ($schedule['id'] ?? null) !== $expectedScheduleId) {
            return $this->reject('schedule_identity_mismatch');
        }
        if (! $this->validDate($date) || trim($employeeId) === '' || trim($shiftTypeId) === '') {
            return $this->reject('assignment_identity_incomplete');
        }
        if ($location !== null && trim($location) === '') {
            return $this->reject('assignment_identity_incomplete');
        }

        $shift = $this->findUniqueShift($schedule['shiftTypes'], $shiftTypeId);
        if ($shift === null || ! is_string($shift['code'] ?? null) || trim($shift['code']) === '' ||
            ! is_int($shift['startTimeMicroseconds'] ?? null) || ! is_int($shift['endTimeMicroseconds'] ?? null)) {
            return $this->reject('shift_definition_missing_or_ambiguous');
        }

        $matches = [];
        foreach ($schedule['months'] as $month) {
            if (! is_array($month) || ! is_array($month['days'] ?? null)) {
                continue;
            }
            $monthValue = $month['month'] ?? null;
            if (! is_string($monthValue) ||
                preg_match('/^([0-9]{4}-[0-9]{2})-[0-9]{2}/', $monthValue, $monthMatch) !== 1 ||
                substr($date, 0, 7) !== $monthMatch[1]) {
                continue;
            }

            foreach ($month['days'] as $day) {
                if (! is_array($day) || ! is_array($day['assignments'] ?? null)) {
                    continue;
                }
                $dayValue = $day['date'] ?? null;
                if (! is_string($dayValue) ||
                    preg_match('/^([0-9]{4}-[0-9]{2}-[0-9]{2})/', $dayValue, $dayMatch) !== 1 ||
                    $dayMatch[1] !== $date) {
                    continue;
                }

                foreach ($day['assignments'] as $assignment) {
                    if (! is_array($assignment) ||
                        ($assignment['shiftTypeId'] ?? null) !== $shiftTypeId ||
                        ! is_string($assignment['employeeId'] ?? null) ||
                        ! $this->matchesEmployee($schedule['employees'], $assignment['employeeId'], $employeeId)) {
                        continue;
                    }
                    $assignmentLocation = $assignment['location'] ?? null;
                    if (($assignmentLocation !== null && ! is_string($assignmentLocation)) ||
                        $assignmentLocation !== $location) {
                        continue;
                    }

                    $assignmentPurpose = $assignment['assignmentPurpose'] ?? 'regularCoverage';
                    $workPoint = $assignment['workPoint'] ?? null;
                    if (! is_string($assignmentPurpose) ||
                        ! in_array($assignmentPurpose, ['regularCoverage', 'breakRelief', 'premiumDuty', 'replacement', 'other'], true) ||
                        ($workPoint !== null && ! is_string($workPoint))) {
                        continue;
                    }
                    $matches[] = [
                        'date' => $date,
                        'schedule_id' => $expectedScheduleId,
                        'employee_id' => $employeeId,
                        'shift_type_id' => $shiftTypeId,
                        'shift_code' => $shift['code'],
                        'location' => $assignmentLocation,
                        'department' => $this->departmentName($schedule, $assignment['employeeId']),
                        'work_point' => is_string($workPoint) ? $workPoint : null,
                        'assignment_purpose' => $assignmentPurpose,
                        'holiday_name' => is_string($day['holidayName'] ?? null) ? $day['holidayName'] : null,
                        'assignment_id' => hash('sha256', implode('|', [
                            $expectedScheduleId,
                            $date,
                            $employeeId,
                            $shiftTypeId,
                            $assignmentLocation ?? '',
                        ])),
                        'start_time_microseconds' => $shift['startTimeMicroseconds'] ?? null,
                        'end_time_microseconds' => $shift['endTimeMicroseconds'] ?? null,
                    ];
                }
            }
        }

        if (count($matches) !== 1) {
            return $this->reject($matches === [] ? 'assignment_not_found' : 'assignment_ambiguous');
        }

        return ['status' => 'matched', ...$matches[0]];
    }

    private function departmentName(array $schedule, string $employeeId): ?string
    {
        $employees = array_values(array_filter(
            $schedule['employees'] ?? [],
            static fn (mixed $employee): bool => is_array($employee) &&
                ($employee['id'] ?? null) === $employeeId,
        ));
        if (count($employees) !== 1 || ! is_string($employees[0]['departmentId'] ?? null)) {
            return null;
        }
        $departmentId = $employees[0]['departmentId'];
        $departments = array_values(array_filter(
            $schedule['departments'] ?? [],
            static fn (mixed $department): bool => is_array($department) &&
                ($department['id'] ?? null) === $departmentId,
        ));

        return count($departments) === 1 && is_string($departments[0]['name'] ?? null)
            ? $departments[0]['name']
            : null;
    }

    private function matchesEmployee(array $employees, string $rosterEmployeeId, string $expected): bool
    {
        $matchingEmployeeIds = [];
        foreach ($employees as $employee) {
            if (! is_array($employee) || ! is_string($employee['id'] ?? null)) {
                continue;
            }
            $fullName = trim((string) ($employee['firstName'] ?? '').' '.(string) ($employee['lastName'] ?? ''));
            $nickname = trim((string) ($employee['nickname'] ?? ''));
            $displayName = $nickname === '' ? $fullName : $fullName.' ('.$nickname.')';
            $aliases = [
                $employee['id'],
                $employee['employeeCode'] ?? null,
                $displayName,
            ];
            if (in_array($expected, $aliases, true)) {
                $matchingEmployeeIds[] = $employee['id'];
            }
        }

        return count($matchingEmployeeIds) === 1 && $matchingEmployeeIds[0] === $rosterEmployeeId;
    }

    private function findUniqueShift(array $shifts, string $shiftTypeId): ?array
    {
        $matches = [];
        foreach ($shifts as $shift) {
            if (is_array($shift) && ($shift['id'] ?? null) === $shiftTypeId) {
                $matches[] = $shift;
            }
        }

        return count($matches) === 1 ? $matches[0] : null;
    }

    private function validDate(string $date): bool
    {
        if (preg_match('/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/', $date) !== 1) {
            return false;
        }
        $parsed = \DateTimeImmutable::createFromFormat('!Y-m-d', $date);

        return $parsed !== false && $parsed->format('Y-m-d') === $date;
    }

    private function reject(string $reason): array
    {
        return ['status' => 'rejected', 'reason' => $reason];
    }
}
