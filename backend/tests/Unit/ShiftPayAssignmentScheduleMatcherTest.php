<?php

namespace Tests\Unit;

use App\Services\ShiftPay\ShiftPayAssignmentScheduleMatcher;
use Tests\TestCase;

class ShiftPayAssignmentScheduleMatcherTest extends TestCase
{
    private ShiftPayAssignmentScheduleMatcher $matcher;

    protected function setUp(): void
    {
        parent::setUp();
        $this->matcher = app(ShiftPayAssignmentScheduleMatcher::class);
    }

    public function test_it_resolves_one_exact_canonical_assignment_to_a_stable_identity(): void
    {
        $result = $this->resolve();

        $this->assertSame('matched', $result['status']);
        $this->assertSame('2026-11-28', $result['date']);
        $this->assertSame('employee-1', $result['employee_id']);
        $this->assertSame('night', $result['shift_type_id']);
        $this->assertSame('N', $result['shift_code']);
        $this->assertSame('Ward A', $result['location']);
        $this->assertSame('Emergency', $result['department']);
        $this->assertSame('Makha Bucha', $result['holiday_name']);
        $this->assertSame($this->identity(), $result['assignment_id']);
    }

    public function test_it_accepts_the_unique_employee_code_alias(): void
    {
        $result = $this->resolve(employeeId: 'E001');

        $this->assertSame('matched', $result['status']);
        $this->assertSame($this->identity('E001'), $result['assignment_id']);
    }

    public function test_it_rejects_schedule_and_date_mismatches(): void
    {
        $this->assertSame('schedule_identity_mismatch', $this->resolve(scheduleId: 'other')['reason']);
        $this->assertSame('assignment_not_found', $this->resolve(date: '2026-11-29')['reason']);
    }

    public function test_it_rejects_employee_shift_and_location_mismatches(): void
    {
        $this->assertSame('assignment_not_found', $this->resolve(employeeId: 'employee-2')['reason']);
        $this->assertSame('shift_definition_missing_or_ambiguous', $this->resolve(shiftTypeId: 'morning')['reason']);
        $this->assertSame('assignment_not_found', $this->resolve(location: 'Ward B')['reason']);
    }

    public function test_distinct_locations_produce_distinct_assignment_identities(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['months'][0]['days'][0]['assignments'][] = [
            'employeeId' => 'employee-1',
            'shiftTypeId' => 'night',
            'location' => 'Ward B',
        ];

        $wardA = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward A');
        $wardB = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward B');

        $this->assertSame('matched', $wardA['status']);
        $this->assertSame('matched', $wardB['status']);
        $this->assertNotSame($wardA['assignment_id'], $wardB['assignment_id']);
    }

    public function test_it_rejects_duplicate_assignment_rows_instead_of_guessing(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['months'][0]['days'][0]['assignments'][] =
            $schedule['schedule']['months'][0]['days'][0]['assignments'][0];

        $result = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward A');

        $this->assertSame('assignment_ambiguous', $result['reason']);
    }

    public function test_it_rejects_duplicate_shift_definitions(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['shiftTypes'][] = $schedule['schedule']['shiftTypes'][0];

        $result = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward A');

        $this->assertSame('shift_definition_missing_or_ambiguous', $result['reason']);
    }

    public function test_it_rejects_invalid_dates_and_incomplete_identity(): void
    {
        $this->assertSame('assignment_identity_incomplete', $this->resolve(date: '2026-02-30')['reason']);
        $this->assertSame('assignment_identity_incomplete', $this->resolve(employeeId: '')['reason']);
        $this->assertSame('assignment_identity_incomplete', $this->resolve(shiftTypeId: '')['reason']);
    }

    public function test_it_rejects_duplicate_employee_definitions(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['employees'][] = $schedule['schedule']['employees'][0];

        $result = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward A');

        $this->assertSame('assignment_not_found', $result['reason']);
    }

    public function test_it_rejects_employee_code_aliases_shared_by_multiple_employees(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['employees'][] = [
            'id' => 'employee-2',
            'employeeCode' => 'E001',
            'firstName' => 'Other',
            'lastName' => 'Person',
        ];

        $result = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'E001', 'night', 'Ward A');

        $this->assertSame('assignment_not_found', $result['reason']);
    }

    public function test_it_rejects_shift_definitions_without_exact_time_boundaries(): void
    {
        $schedule = $this->schedule();
        unset($schedule['schedule']['shiftTypes'][0]['startTimeMicroseconds']);

        $result = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward A');

        $this->assertSame('shift_definition_missing_or_ambiguous', $result['reason']);
    }

    public function test_it_rejects_unsupported_schedule_payloads(): void
    {
        $schedule = $this->schedule();
        $schedule['version'] = 2;

        $result = $this->matcher->resolve($schedule, 'schedule-1', '2026-11-28', 'employee-1', 'night', 'Ward A');

        $this->assertSame('unsupported_schedule_payload', $result['reason']);
    }

    private function resolve(
        string $scheduleId = 'schedule-1',
        string $date = '2026-11-28',
        string $employeeId = 'employee-1',
        string $shiftTypeId = 'night',
        ?string $location = 'Ward A',
    ): array {
        return $this->matcher->resolve($this->schedule(), $scheduleId, $date, $employeeId, $shiftTypeId, $location);
    }

    private function schedule(): array
    {
        return [
            'format' => 'shift-tools.canonical-schedule',
            'version' => 1,
            'schedule' => [
                'id' => 'schedule-1',
                'name' => 'November roster',
                'departments' => [['id' => 'er', 'code' => 'ER', 'name' => 'Emergency']],
                'employees' => [[
                    'id' => 'employee-1',
                    'employeeCode' => 'E001',
                    'firstName' => 'Anan',
                    'lastName' => 'Sukjai',
                    'nickname' => 'Nan',
                    'departmentId' => 'er',
                ]],
                'shiftTypes' => [[
                    'id' => 'night',
                    'code' => 'N',
                    'startTimeMicroseconds' => 72_000_000_000,
                    'endTimeMicroseconds' => 28_800_000_000,
                ]],
                'months' => [[
                    'month' => '2026-11-01T00:00:00.000',
                    'days' => [[
                        'date' => '2026-11-28T00:00:00.000',
                        'holidayName' => 'Makha Bucha',
                        'assignments' => [[
                            'employeeId' => 'employee-1',
                            'shiftTypeId' => 'night',
                            'location' => 'Ward A',
                        ]],
                    ]],
                ]],
            ],
        ];
    }

    private function identity(string $employeeId = 'employee-1'): string
    {
        return hash('sha256', implode('|', [
            'schedule-1',
            '2026-11-28',
            $employeeId,
            'night',
            'Ward A',
        ]));
    }
}
