<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftWorkConfirmationApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'owner-token' => ['sub' => 'google-owner', 'email' => 'owner@example.com', 'email_verified' => true, 'name' => 'Owner'],
            'member-token' => ['sub' => 'google-member', 'email' => 'member@example.com', 'email_verified' => true, 'name' => 'Member'],
            'outsider-token' => ['sub' => 'google-outsider', 'email' => 'outsider@example.com', 'email_verified' => true, 'name' => 'Outsider'],
        ]));
        foreach (['owner-token', 'member-token', 'outsider-token'] as $token) {
            $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
        }
    }

    public function test_member_can_submit_one_canonical_assignment_and_manager_can_independently_approve_it(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $submitted = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'worked-shift-001'],
        )->assertCreated()
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.employee_id', 'E001')
            ->assertJsonPath('data.shift_type_id', 'night')
            ->assertJsonPath('data.scheduled_end_at', '2026-11-28T09:00:00.000000Z')
            ->assertJsonPath('data.schedule_fingerprint', DB::table('schedule_records')->where('schedule_id', 'ward-november')->value('fingerprint'));

        $confirmationId = $submitted->json('data.id');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'worked-shift-001'],
        )->assertOk()->assertJsonPath('data.id', $confirmationId);

        $this->getJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations?status=pending",
            $this->auth('owner-token'),
        )->assertOk()->assertJsonCount(1, 'data');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmationId}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.status', 'approved')
            ->assertJsonPath('data.reviewed_by_user_id', (string) DB::table('users')->where('email', 'owner@example.com')->value('id'));

        $this->assertDatabaseCount('shift_work_confirmation_events', 2);
        $this->assertDatabaseHas('shift_work_confirmation_events', [
            'confirmation_id' => $confirmationId,
            'event_type' => 'submitted',
            'to_status' => 'pending',
        ]);
        $this->assertDatabaseHas('shift_work_confirmation_events', [
            'confirmation_id' => $confirmationId,
            'event_type' => 'approved',
            'from_status' => 'pending',
            'to_status' => 'approved',
        ]);

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'worked-shift-002'],
        )->assertConflict();
    }

    public function test_submitter_cannot_review_their_own_confirmation_and_staff_cannot_review_another_member(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $ownerConfirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('owner-token') + ['Idempotency-Key' => 'owner-worked-shift-001'],
        )->assertCreated()->json('data');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$ownerConfirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertStatus(409);

        $memberConfirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'member-worked-shift-001'],
        )->assertCreated()->json('data');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$memberConfirmation['id']}/approve",
            [],
            $this->auth('member-token'),
        )->assertForbidden();
    }

    public function test_schedule_changes_after_submission_block_approval_until_relinked_and_resubmitted(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'stale-roster-confirmation-001'],
        )->assertCreated()->json('data');

        $current = $this->getJson('/api/v1/schedules/ward-november', $this->auth('owner-token'))->assertOk()->json();
        $changed = $this->schedulePayload();
        $changed['schedule']['name'] = 'November roster revised';
        $this->putJson('/api/v1/schedules/ward-november', [
            'expected_revision' => $current['revision'],
            'schedule' => $changed,
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertStatus(409);
    }

    public function test_confirmation_requires_configured_timezone_and_shift_end(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->linkSchedule($organizationId);

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'missing-timezone-001'],
        )->assertUnprocessable()->assertJsonPath('error.code', 'roster_timezone_required');

        $this->putJson("/api/v1/organizations/{$organizationId}/roster-timezone", [
            'roster_timezone' => 'Asia/Bangkok',
        ], $this->auth('owner-token'))->assertOk();

        $future = $this->confirmationPayload();
        $future['date'] = '2026-11-30';
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $future,
            $this->auth('member-token') + ['Idempotency-Key' => 'future-shift-001'],
        )->assertUnprocessable()->assertJsonPath('error.code', 'shift_not_ended');
    }

    public function test_only_managers_can_link_schedules_or_read_the_confirmation_queue(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $absent = $this->getJson('/api/v1/schedules/ward-november', $this->auth('owner-token'))->assertOk()->json('revision');
        $this->putJson('/api/v1/schedules/ward-november', [
            'expected_revision' => $absent,
            'schedule' => $this->schedulePayload(),
        ], $this->auth('owner-token'))->assertCreated();

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/schedules/ward-november/link",
            [],
            $this->auth('member-token'),
        )->assertForbidden();
        $this->putJson(
            "/api/v1/organizations/{$organizationId}/schedules/ward-november/link",
            [],
            $this->auth('owner-token'),
        )->assertCreated();

        $this->getJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->auth('member-token'),
        )->assertForbidden();
        $this->getJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->auth('outsider-token'),
        )->assertForbidden();
    }

    public function test_monthly_statement_uses_only_approved_current_revision_work_and_is_idempotent(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'per_shift',
            'shift_pay_rule_classification' => 'dailyPaid',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '900.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'statement-profile-001'])
            ->assertCreated();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'statement-work-001'],
        )->assertCreated()->json('data');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data.status', 'approved');

        $statementPath = "/api/v1/organizations/{$organizationId}/shift-pay/statements";
        $issued = $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'statement-2026-11-E001'],
        )->assertCreated()
            ->assertJsonPath('data.status', 'issued')
            ->assertJsonPath('data.total_amount', '900.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.evidence_type', 'approved_work_confirmation')
            ->assertJsonPath('data.snapshot.lines.0.evidence_id', $confirmation['id']);

        $statementId = $issued->json('data.id');
        $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'statement-2026-11-E001'],
        )->assertOk()->assertJsonPath('data.id', $statementId);

        $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-10'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'statement-2026-11-E001'],
        )->assertConflict();

        $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'statement-duplicate-issue'],
        )->assertConflict();

        $this->getJson($statementPath, $this->auth('member-token'))->assertForbidden();
        $this->getJson("{$statementPath}/{$statementId}", $this->auth('outsider-token'))->assertForbidden();
        $this->assertDatabaseCount('shift_pay_monthly_statements', 1);
    }

    public function test_monthly_statement_fails_closed_for_unsupported_actual_work_evidence_basis(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'hourly',
            'shift_pay_rule_classification' => 'dailyPaid',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '150.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'hourly-statement-profile-001'])
            ->assertCreated();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'hourly-statement-work-001'],
        )->assertCreated()->json('data');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'hourly-statement-issue-001'],
        )->assertUnprocessable();

        $this->assertDatabaseCount('shift_pay_monthly_statements', 0);
    }

    public function test_monthly_statement_correction_creates_a_new_immutable_version_with_reason(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $profilePayload = [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'per_shift',
            'shift_pay_rule_classification' => 'dailyPaid',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '900.0000',
            'effective_from' => '2026-11-01',
        ];
        $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $profilePayload,
            $this->auth('owner-token') + ['Idempotency-Key' => 'correction-profile-001'],
        )->assertCreated();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'correction-work-001'],
        )->assertCreated()->json('data');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $statementPath = "/api/v1/organizations/{$organizationId}/shift-pay/statements";
        $original = $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'correction-statement-001'],
        )->assertCreated()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.total_amount', '900.0000')
            ->json('data');

        $profilePayload['base_amount'] = '1000.0000';
        $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $profilePayload,
            $this->auth('owner-token') + ['Idempotency-Key' => 'correction-profile-002'],
        )->assertCreated();

        $correctionPath = "{$statementPath}/{$original['id']}/corrections";
        $corrected = $this->postJson(
            $correctionPath,
            ['reason' => 'อัตราค่าตอบแทนเดิมบันทึกผิด'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'correction-statement-002'],
        )->assertCreated()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.supersedes_statement_id', $original['id'])
            ->assertJsonPath('data.correction_reason', 'อัตราค่าตอบแทนเดิมบันทึกผิด')
            ->assertJsonPath('data.total_amount', '1000.0000')
            ->json('data');

        $this->postJson(
            $correctionPath,
            ['reason' => 'อัตราค่าตอบแทนเดิมบันทึกผิด'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'correction-statement-002'],
        )->assertOk()->assertJsonPath('data.id', $corrected['id']);

        $this->getJson(
            "{$statementPath}/{$original['id']}",
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.total_amount', '900.0000');

        $this->postJson(
            $correctionPath,
            ['reason' => 'attempt to branch old version'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'correction-statement-003'],
        )->assertStatus(409);

        $this->assertDatabaseCount('shift_pay_monthly_statements', 2);
    }

    public function test_monthly_salary_statement_is_issued_for_a_full_month_without_worked_shifts(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'monthly_salary',
            'shift_pay_rule_classification' => 'salaried',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '30000.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'salary-only-profile-001'])
            ->assertCreated();

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'salary-only-statement-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '30000.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.line_type', 'monthly_base_salary');
    }

    public function test_statement_blocks_periods_with_approved_recipient_transfers_until_transfer_evidence_is_reconciled(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'per_shift',
            'shift_pay_rule_classification' => 'dailyPaid',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '900.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'transfer-block-profile-001'])
            ->assertCreated();

        $ownerId = DB::table('users')->where('email', 'owner@example.com')->value('id');
        $transactionId = 'b7a6c8c2-41ef-4ef5-8c3f-6f2a4d8b1001';
        DB::table('shift_transactions')->insert([
            'id' => $transactionId,
            'mode' => 'organization',
            'type' => 'giveUp',
            'organization_id' => $organizationId,
            'created_by_user_id' => $ownerId,
            'status' => 'approved',
            'sync_status' => 'not_started',
            'version' => 1,
            'idempotency_key' => 'transfer-block-transaction-001',
            'request_hash' => hash('sha256', 'transfer-block-transaction-001'),
            'metadata' => json_encode(['schedule_id' => 'ward-november'], JSON_THROW_ON_ERROR),
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('shift_transaction_transfers')->insert([
            'transaction_id' => $transactionId,
            'transfer_key' => str_repeat('a', 64),
            'shift_id' => str_repeat('b', 64),
            'from_employee_id' => 'EMP-OWNER',
            'to_employee_id' => 'E001',
            'shift_code' => 'N',
            'starts_at' => '2026-11-28 01:00:00',
            'ends_at' => '2026-11-28 09:00:00',
            'purpose' => 'giveUp',
            'fulfilled_at' => null,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'transfer-block-statement-001'],
        )->assertUnprocessable()
            ->assertJsonPath('message', 'This month contains an approved transferred shift. Transfer fulfillment, recipient identity and Calendar event evidence must be reconciled before issuing the statement.');

        $this->assertDatabaseCount('shift_pay_monthly_statements', 0);
    }

    private function createOrganizationWithMember(): string
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => DB::table('users')->where('email', 'member@example.com')->value('id'),
            'employee_id' => 'E001',
            'role' => 'staff',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return $organization['id'];
    }

    private function configureSchedule(string $organizationId, string $employeeId = 'E001'): void
    {
        $this->linkSchedule($organizationId, $employeeId);
        $this->putJson("/api/v1/organizations/{$organizationId}/roster-timezone", [
            'roster_timezone' => 'Asia/Bangkok',
        ], $this->auth('owner-token'))->assertOk();
    }

    private function linkSchedule(string $organizationId, string $employeeId = 'E001'): void
    {
        $absent = $this->getJson('/api/v1/schedules/ward-november', $this->auth('owner-token'))
            ->assertOk()->json('revision');
        $this->putJson('/api/v1/schedules/ward-november', [
            'expected_revision' => $absent,
            'schedule' => $this->schedulePayload(),
        ], $this->auth('owner-token'))->assertCreated();

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/schedules/ward-november/link",
            [],
            $this->auth('owner-token'),
        )->assertCreated();
    }

    private function schedulePayload(string $employeeId = 'E001'): array
    {
        return [
            'format' => 'shift-tools.canonical-schedule',
            'version' => 1,
            'schedule' => [
                'id' => 'ward-november',
                'name' => 'November roster',
                'departments' => [],
                'employees' => [
                    [
                        'id' => 'employee-1',
                        'employeeCode' => 'E001',
                        'firstName' => 'Anan',
                        'lastName' => 'Sukjai',
                        'nickname' => '',
                    ],
                    [
                        'id' => 'employee-2',
                        'employeeCode' => 'EMP-OWNER',
                        'firstName' => 'Owner',
                        'lastName' => 'Person',
                        'nickname' => '',
                    ],
                ],
                'shiftTypes' => [[
                    'id' => 'night',
                    'code' => 'N',
                    'name' => 'Night',
                    'startTimeMicroseconds' => 28_800_000_000,
                    'endTimeMicroseconds' => 57_600_000_000,
                    'workingHours' => 8,
                ]],
                'months' => [[
                    'month' => '2026-11-01T00:00:00.000',
                    'days' => [[
                        'date' => '2026-11-28T00:00:00.000',
                        'assignments' => [
                            ['employeeId' => 'employee-1', 'shiftTypeId' => 'night', 'location' => 'Ward A'],
                            ['employeeId' => 'employee-2', 'shiftTypeId' => 'night', 'location' => 'Ward A'],
                        ],
                    ], [
                        'date' => '2026-11-30T00:00:00.000',
                        'assignments' => [
                            ['employeeId' => 'employee-1', 'shiftTypeId' => 'night', 'location' => 'Ward A'],
                            ['employeeId' => 'employee-2', 'shiftTypeId' => 'night', 'location' => 'Ward A'],
                        ],
                    ]],
                ]],
            ],
        ];
    }

    private function confirmationPayload(string $employeeId = 'E001'): array
    {
        return [
            'schedule_id' => 'ward-november',
            'date' => '2026-11-28',
            'shift_type_id' => 'night',
            'location' => 'Ward A',
        ];
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
