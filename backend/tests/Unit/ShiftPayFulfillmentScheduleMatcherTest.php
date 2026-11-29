<?php

namespace Tests\Unit;

use App\Services\ShiftPay\ShiftPayFulfillmentScheduleMatcher;
use Tests\TestCase;

class ShiftPayFulfillmentScheduleMatcherTest extends TestCase
{
    private ShiftPayFulfillmentScheduleMatcher $matcher;

    protected function setUp(): void
    {
        parent::setUp();
        $this->matcher = app(ShiftPayFulfillmentScheduleMatcher::class);
    }

    public function test_it_matches_the_exact_canonical_assignment_using_stable_identity(): void
    {
        $result = $this->matcher->resolve(
            $this->schedule(),
            'schedule-1',
            $this->transfer(),
            'Asia/Bangkok',
        );

        $this->assertSame('matched', $result['status']);
        $this->assertSame('2026-11-28', $result['date']);
        $this->assertSame('night', $result['shift_type_id']);
        $this->assertSame('employee-1', $result['employee_id']);
        $this->assertSame('Ward A', $result['location']);
        $this->assertSame('Emergency', $result['department']);
        $this->assertSame('Makha Bucha', $result['holiday_name']);
    }

    public function test_it_resolves_the_employee_code_used_by_transaction_participants(): void
    {
        $transfer = $this->transfer();
        $transfer['from_employee_id'] = 'E001';
        $transfer['shift_id'] = $this->identity('E001');

        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $transfer, 'Asia/Bangkok');

        $this->assertSame('matched', $result['status']);
    }

    public function test_it_rejects_a_different_schedule_identity(): void
    {
        $result = $this->matcher->resolve($this->schedule(), 'another-schedule', $this->transfer(), 'Asia/Bangkok');

        $this->assertSame('schedule_identity_mismatch', $result['reason']);
    }

    public function test_it_rejects_a_location_that_differs_from_the_source_assignment(): void
    {
        $transfer = $this->transfer();
        $transfer['location'] = 'Ward B';

        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $transfer, 'Asia/Bangkok');

        $this->assertSame('source_assignment_not_found', $result['reason']);
    }

    public function test_it_rejects_a_shift_duration_that_differs_from_the_source_definition(): void
    {
        $transfer = $this->transfer();
        $transfer['ends_at'] = '2026-11-29T02:00:00Z';

        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $transfer, 'Asia/Bangkok');

        $this->assertSame('source_assignment_not_found', $result['reason']);
    }

    public function test_it_rejects_timestamps_without_an_explicit_offset(): void
    {
        $transfer = $this->transfer();
        $transfer['starts_at'] = '2026-11-28 20:00:00';
        $transfer['ends_at'] = '2026-11-29 08:00:00';

        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $transfer, 'Asia/Bangkok');

        $this->assertSame('transfer_time_invalid', $result['reason']);
    }

    public function test_it_rejects_an_invalid_roster_timezone(): void
    {
        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $this->transfer(), 'Not/A_Timezone');

        $this->assertSame('roster_timezone_invalid', $result['reason']);
    }

    public function test_it_rejects_a_different_start_time_even_when_duration_matches(): void
    {
        $transfer = $this->transfer();
        $transfer['starts_at'] = '2026-11-28T14:00:00Z';
        $transfer['ends_at'] = '2026-11-29T02:00:00Z';

        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $transfer, 'Asia/Bangkok');

        $this->assertSame('source_assignment_not_found', $result['reason']);
    }

    public function test_it_rejects_duplicate_matching_assignments_instead_of_guessing(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['months'][0]['days'][0]['assignments'][] =
            $schedule['schedule']['months'][0]['days'][0]['assignments'][0];

        $result = $this->matcher->resolve($schedule, 'schedule-1', $this->transfer(), 'Asia/Bangkok');

        $this->assertSame('source_assignment_ambiguous', $result['reason']);
    }

    public function test_it_rejects_legacy_transfer_rows_without_shift_type_context(): void
    {
        $transfer = $this->transfer();
        unset($transfer['shift_type_id']);

        $result = $this->matcher->resolve($this->schedule(), 'schedule-1', $transfer, 'Asia/Bangkok');

        $this->assertSame('transfer_identity_incomplete', $result['reason']);
    }

    public function test_it_rejects_an_unsupported_schedule_schema(): void
    {
        $schedule = $this->schedule();
        $schedule['version'] = 2;

        $result = $this->matcher->resolve($schedule, 'schedule-1', $this->transfer(), 'Asia/Bangkok');

        $this->assertSame('unsupported_schedule_payload', $result['reason']);
    }

    private function schedule(): array
    {
        return [
            'format' => 'shift-tools.canonical-schedule',
            'version' => 1,
            'schedule' => [
                'id' => 'schedule-1',
                'name' => 'November roster',
                'departments' => [
                    ['id' => 'er', 'code' => 'ER', 'name' => 'Emergency'],
                ],
                'employees' => [
                    [
                        'id' => 'employee-1',
                        'employeeCode' => 'E001',
                        'firstName' => 'Anan',
                        'lastName' => 'Sukjai',
                        'nickname' => 'Nan',
                        'departmentId' => 'er',
                        'position' => 'Nurse',
                        'active' => true,
                    ],
                ],
                'shiftTypes' => [
                    [
                        'id' => 'night',
                        'code' => 'N',
                        'name' => 'Night',
                        'startTimeMicroseconds' => 72_000_000_000,
                        'endTimeMicroseconds' => 28_800_000_000,
                        'workingHours' => 12,
                    ],
                ],
                'months' => [
                    [
                        'month' => '2026-11-01T00:00:00.000',
                        'days' => [
                            [
                                'date' => '2026-11-28T00:00:00.000',
                                'holidayName' => 'Makha Bucha',
                                'assignments' => [
                                    [
                                        'employeeId' => 'employee-1',
                                        'shiftTypeId' => 'night',
                                        'remark' => null,
                                        'location' => 'Ward A',
                                    ],
                                ],
                            ],
                        ],
                    ],
                ],
            ],
        ];
    }

    private function transfer(): array
    {
        return [
            'shift_id' => $this->identity('employee-1'),
            'shift_type_id' => 'night',
            'from_employee_id' => 'employee-1',
            'to_employee_id' => 'employee-2',
            'shift_code' => 'N',
            'location' => 'Ward A',
            'starts_at' => '2026-11-28T13:00:00Z',
            'ends_at' => '2026-11-29T01:00:00Z',
        ];
    }

    private function identity(string $employeeId): string
    {
        return hash('sha256', implode('|', [
            'schedule-1',
            '2026-11-28',
            $employeeId,
            'night',
        ]));
    }
}
