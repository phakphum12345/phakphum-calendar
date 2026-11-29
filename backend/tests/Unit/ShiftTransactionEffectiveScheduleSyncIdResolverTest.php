<?php

namespace Tests\\Unit;

use App\\Services\\ShiftTransactions\\ShiftTransactionEffectiveScheduleSyncIdResolver;
use Tests\\TestCase;

class ShiftTransactionEffectiveScheduleSyncIdResolverTest extends TestCase
{
    private ShiftTransactionEffectiveScheduleSyncIdResolver $resolver;

    protected function setUp(): void
    {
        parent::setUp();
        $this->resolver = app(ShiftTransactionEffectiveScheduleSyncIdResolver::class);
    }

    public function test_it_derives_recipient_side_sync_id_from_the_effective_schedule(): void
    {
        $schedule = $this->schedule();
        $result = $this->resolver->resolve(
            $schedule,
            'schedule-1',
            [$this->transfer()],
            'give-up',
            'Asia/Bangkok',
        );

        $expected = 'sce-'.substr(hash('sha256', 'schedule-1|2026-11-28|employee-b|night|0'), 0, 32);
        $sourceSide = 'sce-'.substr(hash('sha256', 'schedule-1|2026-11-28|employee-a|night|0'), 0, 32);

        $this->assertSame('matched', $result['status']);
        $this->assertSame($expected, $result['sync_id']);
        $this->assertNotSame($sourceSide, $result['sync_id']);
    }

    public function test_it_rejects_an_ambiguous_recipient_assignment(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['months'][0]['days'][0]['assignments'][] = [
            'employeeId' => 'employee-b',
            'shiftTypeId' => 'night',
            'location' => 'Ward A',
        ];

        $result = $this->resolver->resolve(
            $schedule,
            'schedule-1',
            [$this->transfer()],
            'give-up',
            'Asia/Bangkok',
        );

        $this->assertSame('recipient_assignment_ambiguous', $result['reason']);
    }

    public function test_it_rejects_a_recipient_who_is_not_in_the_canonical_roster(): void
    {
        $transfer = $this->transfer();
        $transfer['to_employee_id'] = 'unknown-employee';

        $result = $this->resolver->resolve(
            $this->schedule(),
            'schedule-1',
            [$transfer],
            'give-up',
            'Asia/Bangkok',
        );

        $this->assertSame('recipient_employee_not_found_or_ambiguous', $result['reason']);
    }

    public function test_it_applies_all_exchange_legs_before_deriving_recipient_event_ids(): void
    {
        $schedule = $this->schedule();
        $schedule['schedule']['shiftTypes'][] = [
            'id' => 'morning',
            'code' => 'M',
            'name' => 'Morning',
            'startTimeMicroseconds' => 28800000000,
            'endTimeMicroseconds' => 57600000000,
        ];
        $schedule['schedule']['months'][0]['days'][0]['assignments'][] = [
            'employeeId' => 'employee-b',
            'shiftTypeId' => 'morning',
            'location' => 'Ward B',
        ];
        $second = [
            'transfer_key' => 'return',
            'shift_id' => hash('sha256', 'schedule-1|2026-11-28|B|morning'),
            'shift_type_id' => 'morning',
            'from_employee_id' => 'B',
            'to_employee_id' => 'A',
            'shift_code' => 'M',
            'location' => 'Ward B',
            'starts_at' => '2026-11-28T01:00:00Z',
            'ends_at' => '2026-11-28T09:00:00Z',
        ];

        $result = $this->resolver->resolve(
            $schedule,
            'schedule-1',
            [$this->transfer(), $second],
            'return',
            'Asia/Bangkok',
        );

        $expected = 'sce-'.substr(hash('sha256', 'schedule-1|2026-11-28|employee-a|morning|0'), 0, 32);
        $this->assertSame('matched', $result['status']);
        $this->assertSame($expected, $result['sync_id']);
    }

    private function schedule(): array
    {
        return [
            'format' => 'shift-tools.canonical-schedule',
            'version' => 1,
            'schedule' => [
                'id' => 'schedule-1',
                'employees' => [
                    ['id' => 'employee-a', 'employeeCode' => 'A', 'firstName' => 'Alice', 'lastName' => 'Nurse', 'nickname' => ''],
                    ['id' => 'employee-b', 'employeeCode' => 'B', 'firstName' => 'Bob', 'lastName' => 'Nurse', 'nickname' => ''],
                ],
                'shiftTypes' => [[
                    'id' => 'night',
                    'code' => 'N',
                    'name' => 'Night',
                    'startTimeMicroseconds' => 72000000000,
                    'endTimeMicroseconds' => 28800000000,
                ]],
                'months' => [[
                    'month' => '2026-11-01T00:00:00.000',
                    'days' => [[
                        'date' => '2026-11-28T00:00:00.000',
                        'assignments' => [[
                            'employeeId' => 'employee-a',
                            'shiftTypeId' => 'night',
                            'location' => 'Ward A',
                        ]],
                    ]],
                ]],
            ],
        ];
    }

    private function transfer(): array
    {
        return [
            'transfer_key' => 'give-up',
            'shift_id' => hash('sha256', 'schedule-1|2026-11-28|A|night'),
            'shift_type_id' => 'night',
            'from_employee_id' => 'A',
            'to_employee_id' => 'B',
            'shift_code' => 'N',
            'location' => 'Ward A',
            'starts_at' => '2026-11-28T13:00:00Z',
            'ends_at' => '2026-11-29T01:00:00Z',
        ];
    }
}
