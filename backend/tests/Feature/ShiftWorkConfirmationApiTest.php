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
            'other-owner-token' => ['sub' => 'google-other-owner', 'email' => 'other-owner@example.com', 'email_verified' => true, 'name' => 'Other Owner'],
        ]));
        foreach (['owner-token', 'member-token', 'outsider-token', 'other-owner-token'] as $token) {
            $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
        }
    }

    public function test_work_confirmation_and_monthly_statement_endpoints_are_tenant_isolated(): void
    {
        $organizationA = $this->createOrganizationWithMember();
        $organizationB = $this->postJson('/api/v1/organizations', [
            'name' => 'Other Radiology',
            'employee_id' => 'EMP-OTHER',
        ], $this->auth('other-owner-token'))->assertCreated()->json('data');

        $this->configureSchedule($organizationA);
        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationA}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'tenant-a-confirmation-001'],
        )->assertCreated()->json('data');

        $this->getJson(
            "/api/v1/organizations/{$organizationA}/work-confirmations?status=pending",
            $this->auth('other-owner-token'),
        )->assertForbidden();
        $this->getJson(
            "/api/v1/organizations/{$organizationB['id']}/work-confirmations",
            $this->auth('owner-token'),
        )->assertForbidden();
        $this->postJson(
            "/api/v1/organizations/{$organizationB['id']}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'tenant-a-submit-to-b-001'],
        )->assertForbidden();
        $this->postJson(
            "/api/v1/organizations/{$organizationA}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('other-owner-token'),
        )->assertForbidden();

        foreach ([
            [$organizationA, 'E001', 'owner-token', 'tenant-a-salary-profile-001'],
            [$organizationB['id'], 'EMP-OTHER', 'other-owner-token', 'tenant-b-salary-profile-001'],
        ] as [$organizationId, $employeeId, $ownerToken, $idempotencyKey]) {
            $this->postJson('/api/v1/shift-pay/employment-profiles', [
                'organization_id' => $organizationId,
                'employee_id' => $employeeId,
                'employment_relationship' => 'employee',
                'employment_term' => 'permanent',
                'compensation_basis' => 'monthly_salary',
                'shift_pay_rule_classification' => 'salaried',
                'payment_frequency' => 'monthly',
                'currency_code' => 'THB',
                'base_amount' => '30000.0000',
                'effective_from' => '2026-11-01',
            ], $this->auth($ownerToken) + ['Idempotency-Key' => $idempotencyKey])
                ->assertCreated();
        }

        $statementA = $this->postJson(
            "/api/v1/organizations/{$organizationA}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'tenant-a-statement-001'],
        )->assertCreated()->json('data');
        $this->getJson(
            "/api/v1/organizations/{$organizationA}/shift-pay/statements",
            $this->auth('other-owner-token'),
        )->assertForbidden();
        $this->getJson(
            "/api/v1/organizations/{$organizationB['id']}/shift-pay/statements",
            $this->auth('owner-token'),
        )->assertForbidden();
        $this->getJson(
            "/api/v1/organizations/{$organizationA}/shift-pay/statements/{$statementA['id']}",
            $this->auth('other-owner-token'),
        )->assertForbidden();
        $this->getJson(
            "/api/v1/organizations/{$organizationB['id']}/shift-pay/statements/{$statementA['id']}",
            $this->auth('owner-token'),
        )->assertForbidden();
        $this->postJson(
            "/api/v1/organizations/{$organizationA}/shift-pay/statements/{$statementA['id']}/corrections",
            ['reason' => 'Cross-tenant attempt'],
            $this->auth('other-owner-token') + ['Idempotency-Key' => 'tenant-b-correct-a-001'],
        )->assertForbidden();
        $this->postJson(
            "/api/v1/organizations/{$organizationB['id']}/shift-pay/statements/{$statementA['id']}/corrections",
            ['reason' => 'Cross-tenant attempt'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'tenant-a-correct-b-001'],
        )->assertForbidden();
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
        $futureDate = $this->futureRosterDate();
        $this->linkSchedule($organizationId, additionalDate: $futureDate);

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'missing-timezone-001'],
        )->assertUnprocessable()->assertJsonPath('error.code', 'roster_timezone_required');

        $this->putJson("/api/v1/organizations/{$organizationId}/roster-timezone", [
            'roster_timezone' => 'Asia/Bangkok',
        ], $this->auth('owner-token'))->assertOk();

        $future = $this->confirmationPayload();
        $future['date'] = $futureDate;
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

    public function test_hourly_monthly_statement_uses_manager_approved_actual_hours_not_scheduled_duration(): void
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
            'base_amount' => '200.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'hourly-actual-profile-001'])
            ->assertCreated();

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [[
                'id' => 'hourly-premium-for-other-shift',
                'employment_type' => 'dailyPaid',
                'day_category' => 'regularWeekday',
                'shift_type_id' => 'day',
                'fixed_amount' => '500.0000',
                'active' => true,
            ]],
        ], $this->auth('member-token'))->assertOk();

        $payload = array_merge($this->confirmationPayload(), ['actual_hours' => '7.50']);
        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $payload,
            $this->auth('member-token') + ['Idempotency-Key' => 'hourly-actual-work-001'],
        )->assertCreated()
            ->assertJsonPath('data.actual_hours', '7.50')
            ->json('data');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            array_merge($this->confirmationPayload(), ['actual_hours' => '8.00']),
            $this->auth('member-token') + ['Idempotency-Key' => 'hourly-actual-work-001'],
        )->assertConflict();

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data.actual_hours', '7.50');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'hourly-actual-statement-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '1500.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.line_type', 'worked_hours')
            ->assertJsonPath('data.snapshot.lines.0.actual_hours', '7.50')
            ->assertJsonPath('data.snapshot.lines.0.base_hourly_rate', '200.0000')
            ->assertJsonPath('data.snapshot.lines.0.amount', '1500.0000');
    }

    public function test_daily_statement_aggregates_approved_workday_units_once_per_date(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'daily',
            'shift_pay_rule_classification' => 'dailyPaid',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '800.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'daily-workday-profile-001'])
            ->assertCreated();

        $night = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            array_merge($this->confirmationPayload(), ['workday_units' => '0.50']),
            $this->auth('member-token') + ['Idempotency-Key' => 'daily-night-confirmation-001'],
        )->assertCreated()->json('data');
        $day = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            array_merge($this->confirmationPayload(), [
                'shift_type_id' => 'day',
                'workday_units' => '0.50',
            ]),
            $this->auth('member-token') + ['Idempotency-Key' => 'daily-day-confirmation-001'],
        )->assertCreated()->json('data');

        foreach ([$night, $day] as $confirmation) {
            $this->postJson(
                "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
                [],
                $this->auth('owner-token'),
            )->assertOk()->assertJsonPath('data.workday_units', '0.50');
        }

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'daily-workday-statement-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '800.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.line_type', 'worked_day')
            ->assertJsonPath('data.snapshot.lines.0.workday_units', '1.00')
            ->assertJsonPath('data.snapshot.lines.0.base_daily_rate', '800.0000')
            ->assertJsonCount(2, 'data.snapshot.lines.0.evidence_ids');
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
        $statementResponse = $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'statement-2026-11-E001'],
        );
        $issued = $statementResponse->assertCreated()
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

    public function test_employee_can_read_only_their_own_issued_monthly_statements(): void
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
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'self-view-profile-001'])
            ->assertCreated();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'self-view-work-001'],
        )->assertCreated()->json('data');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'self-view-statement-001'],
        )->assertCreated();

        $selfPath = "/api/v1/organizations/{$organizationId}/shift-pay/my-statements";
        $this->getJson($selfPath.'?period=2026-11', $this->auth('member-token'))
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.employee_id', 'E001')
            ->assertJsonPath('data.0.total_amount', '900.0000');

        // A client-supplied employee ID cannot switch the authenticated scope.
        $this->getJson($selfPath.'?employee_id=EMP-OWNER', $this->auth('member-token'))
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.employee_id', 'E001');

        // The owner can see only the owner membership's own employee ID, not E001.
        $this->getJson($selfPath, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonCount(0, 'data');
        $this->getJson($selfPath, $this->auth('outsider-token'))
            ->assertForbidden();
        $this->getJson($selfPath.'?period=2026-13', $this->auth('member-token'))
            ->assertUnprocessable();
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
            ->assertJsonPath('message', 'This month contains a transferred shift without complete recipient fulfillment, current Schedule revision and verified Google Calendar evidence.');

        $this->assertDatabaseCount('shift_pay_monthly_statements', 0);
    }

    public function test_monthly_statement_includes_only_fulfilled_transfers_with_current_verified_calendar_evidence(): void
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
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'transfer-pay-profile-001'])
            ->assertCreated();

        $ownerId = DB::table('users')->where('email', 'owner@example.com')->value('id');
        $schedule = DB::table('schedule_records')
            ->where('owner_user_id', $ownerId)
            ->where('schedule_id', 'ward-november')
            ->first();
        $transactionId = 'b7a6c8c2-41ef-4ef5-8c3f-6f2a4d8b1002';
        $transferKey = str_repeat('c', 64);
        DB::table('shift_transactions')->insert([
            'id' => $transactionId,
            'mode' => 'organization',
            'type' => 'give_up',
            'organization_id' => $organizationId,
            'created_by_user_id' => $ownerId,
            'status' => 'completed',
            'sync_status' => 'synced',
            'version' => 5,
            'idempotency_key' => 'transfer-pay-transaction-001',
            'request_hash' => hash('sha256', 'transfer-pay-transaction-001'),
            'metadata' => json_encode(['schedule_id' => 'ward-november'], JSON_THROW_ON_ERROR),
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('shift_transaction_transfers')->insert([
            'transaction_id' => $transactionId,
            'transfer_key' => $transferKey,
            'shift_id' => hash('sha256', implode('|', ['ward-november', '2026-11-28', 'EMP-OWNER', 'night'])),
            'from_employee_id' => 'EMP-OWNER',
            'to_employee_id' => 'E001',
            'shift_code' => 'N',
            'shift_type_id' => 'night',
            'location' => 'Ward A',
            'starts_at' => '2026-11-28 01:00:00',
            'ends_at' => '2026-11-28 09:00:00',
            'purpose' => 'giveUp',
            'fulfilled_at' => '2026-11-28 10:00:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        $recipientUserId = DB::table('users')->where('email', 'member@example.com')->value('id');
        DB::table('shift_transaction_participants')->insert([
            'transaction_id' => $transactionId,
            'user_id' => $recipientUserId,
            'employee_id' => 'E001',
            'role' => 'recipient',
            'confirmed_at' => '2026-11-27 12:00:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('shift_transaction_events')->insert([
            'transaction_id' => $transactionId,
            'organization_id' => $organizationId,
            'actor_user_id' => $recipientUserId,
            'event_type' => 'fulfill',
            'transaction_version' => 5,
            'event_data' => json_encode(['transfer_id' => $transferKey], JSON_THROW_ON_ERROR),
            'occurred_at' => '2026-11-28 10:00:00',
        ]);
        DB::table('shift_transaction_calendar_events')->insert([
            'transaction_id' => $transactionId,
            'transfer_key' => $transferKey,
            'provider' => 'google',
            'calendar_id' => 'primary',
            'event_id' => 'verified-google-event-001',
            'etag' => 'etag-001',
            'sync_id' => 'sce-'.str_repeat('1', 32),
            'synced_at' => '2026-11-28 09:10:00',
            'verification_status' => 'verified',
            'verified_google_subject' => 'google-owner',
            'verified_etag' => 'etag-001',
            'verification_fingerprint' => hash('sha256', 'verified-transfer-001'),
            'verified_schedule_fingerprint' => $schedule->fingerprint,
            'verified_at' => '2026-11-28 09:30:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $issued = $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'transfer-pay-statement-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '900.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.line_type', 'transferred_shift')
            ->assertJsonPath('data.snapshot.lines.0.evidence_type', 'verified_fulfilled_shift_transfer')
            ->assertJsonPath('data.snapshot.lines.0.calendar_event_id', 'verified-google-event-001');

        $this->assertSame($transferKey, $issued->json('data.snapshot.lines.0.transfer_id'));
        $this->assertDatabaseCount('shift_pay_monthly_statements', 1);
    }

    public function test_monthly_statement_rejects_transfer_evidence_after_the_source_schedule_changes(): void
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
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'transfer-stale-profile-001'])
            ->assertCreated();

        $ownerId = DB::table('users')->where('email', 'owner@example.com')->value('id');
        $schedule = DB::table('schedule_records')
            ->where('owner_user_id', $ownerId)
            ->where('schedule_id', 'ward-november')
            ->first();
        $transactionId = 'b7a6c8c2-41ef-4ef5-8c3f-6f2a4d8b1003';
        $transferKey = str_repeat('d', 64);
        DB::table('shift_transactions')->insert([
            'id' => $transactionId,
            'mode' => 'organization',
            'type' => 'give_up',
            'organization_id' => $organizationId,
            'created_by_user_id' => $ownerId,
            'status' => 'completed',
            'sync_status' => 'synced',
            'version' => 5,
            'idempotency_key' => 'transfer-stale-transaction-001',
            'request_hash' => hash('sha256', 'transfer-stale-transaction-001'),
            'metadata' => json_encode(['schedule_id' => 'ward-november'], JSON_THROW_ON_ERROR),
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('shift_transaction_transfers')->insert([
            'transaction_id' => $transactionId,
            'transfer_key' => $transferKey,
            'shift_id' => 'recipient-assignment-stale',
            'from_employee_id' => 'EMP-OWNER',
            'to_employee_id' => 'E001',
            'shift_code' => 'N',
            'shift_type_id' => 'night',
            'location' => 'Ward A',
            'starts_at' => '2026-11-28 01:00:00',
            'ends_at' => '2026-11-28 09:00:00',
            'purpose' => 'giveUp',
            'fulfilled_at' => '2026-11-28 10:00:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        $recipientUserId = DB::table('users')->where('email', 'member@example.com')->value('id');
        DB::table('shift_transaction_participants')->insert([
            'transaction_id' => $transactionId,
            'user_id' => $recipientUserId,
            'employee_id' => 'E001',
            'role' => 'recipient',
            'confirmed_at' => '2026-11-27 12:00:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('shift_transaction_events')->insert([
            'transaction_id' => $transactionId,
            'organization_id' => $organizationId,
            'actor_user_id' => $recipientUserId,
            'event_type' => 'fulfill',
            'transaction_version' => 5,
            'event_data' => json_encode(['transfer_id' => $transferKey], JSON_THROW_ON_ERROR),
            'occurred_at' => '2026-11-28 10:00:00',
        ]);
        DB::table('shift_transaction_calendar_events')->insert([
            'transaction_id' => $transactionId,
            'transfer_key' => $transferKey,
            'provider' => 'google',
            'calendar_id' => 'primary',
            'event_id' => 'verified-google-event-stale',
            'etag' => 'etag-stale',
            'sync_id' => 'sce-'.str_repeat('2', 32),
            'synced_at' => '2026-11-28 09:10:00',
            'verification_status' => 'verified',
            'verified_google_subject' => 'google-owner',
            'verified_etag' => 'etag-stale',
            'verification_fingerprint' => hash('sha256', 'verified-transfer-stale'),
            'verified_schedule_fingerprint' => $schedule->fingerprint,
            'verified_at' => '2026-11-28 09:30:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('schedule_records')->where('id', $schedule->id)->update([
            'fingerprint' => hash('sha256', 'changed-schedule'),
            'generation' => ((int) $schedule->generation) + 1,
            'updated_at' => now(),
        ]);

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'transfer-stale-statement-001'],
        )->assertUnprocessable()
            ->assertJsonPath('message', 'This month contains a transferred shift without complete recipient fulfillment, current Schedule revision and verified Google Calendar evidence.');

        $this->assertDatabaseCount('shift_pay_monthly_statements', 0);
    }

    public function test_monthly_statement_uses_the_employee_personal_shift_rule_instead_of_general_rate(): void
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
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'statement-rule-profile-001'])
            ->assertCreated();

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [[
                'id' => 'personal-night-rate',
                'employment_type' => 'dailyPaid',
                'day_category' => 'regularWeekday',
                'shift_type_id' => 'night',
                'assignment_purpose' => 'regularCoverage',
                'treatment' => 'additionalPay',
                'fixed_amount' => '1250.0000',
                'multiplier' => 1,
                'effective_from' => '2026-11-01',
                'active' => true,
            ]],
        ], $this->auth('member-token'))->assertOk();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'statement-rule-work-001'],
        )->assertCreated()->json('data');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $issued = $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'statement-rule-issue-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '1250.0000')
            ->assertJsonPath('data.snapshot.lines.0.rule_id', 'personal-night-rate')
            ->assertJsonPath('data.snapshot.lines.0.rule_source', 'personal')
            ->assertJsonPath('data.snapshot.lines.0.rate_source', 'personal_shift_pay_rule');
    }

    public function test_hybrid_monthly_statement_requires_selection_then_honors_both_source_priorities_and_corrections(): void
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
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'hybrid-statement-profile-001'])
            ->assertCreated();

        $personalRule = [
            'id' => 'personal-night-hybrid',
            'employment_type' => 'dailyPaid',
            'day_category' => 'regularWeekday',
            'shift_type_id' => 'night',
            'assignment_purpose' => 'regularCoverage',
            'treatment' => 'additionalPay',
            'fixed_amount' => '1250.0000',
            'active' => true,
        ];
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 0,
            'organization_id' => $organizationId,
            'hybrid_priority' => 'requireSelection',
            'personal_rules' => [$personalRule],
        ], $this->auth('member-token'))->assertOk()
            ->assertJsonPath('data.version', 1);

        $this->putJson("/api/v1/organizations/{$organizationId}/shift-pay-rules", [
            'expected_version' => 0,
            'currency_code' => 'THB',
            'rules' => [[
                'id' => 'organization-night-hybrid',
                'employment_type' => 'dailyPaid',
                'day_category' => 'regularWeekday',
                'shift_type_id' => 'night',
                'assignment_purpose' => 'regularCoverage',
                'treatment' => 'additionalPay',
                'fixed_amount' => '1600.0000',
                'active' => true,
            ]],
        ], $this->auth('owner-token'))->assertOk();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'hybrid-statement-work-001'],
        )->assertCreated()->json('data');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $statementPath = "/api/v1/organizations/{$organizationId}/shift-pay/statements";
        $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'hybrid-require-selection-001'],
        )->assertUnprocessable()
            ->assertJsonPath('message', 'Hybrid Shift Pay rules matched both sources. Set an explicit Personal-first or Organization-first priority before issuing this statement.');
        $this->assertDatabaseCount('shift_pay_monthly_statements', 0);

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 1,
            'organization_id' => $organizationId,
            'hybrid_priority' => 'personalFirst',
        ], $this->auth('member-token'))->assertOk()
            ->assertJsonPath('data.version', 2);

        $issued = $this->postJson(
            $statementPath,
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'hybrid-personal-first-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '1250.0000')
            ->assertJsonPath('data.snapshot.lines.0.rule_id', 'personal-night-hybrid')
            ->assertJsonPath('data.snapshot.lines.0.rule_source', 'personal');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 2,
            'organization_id' => $organizationId,
            'hybrid_priority' => 'organizationFirst',
        ], $this->auth('member-token'))->assertOk()
            ->assertJsonPath('data.version', 3);

        $corrected = $this->postJson(
            "{$statementPath}/{$issued->json('data.id')}/corrections",
            ['reason' => 'เปลี่ยนลำดับการเลือกกฎเป็น Organization-first ตามข้อตกลง'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'hybrid-organization-first-correction-001'],
        )->assertCreated()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.total_amount', '1600.0000')
            ->assertJsonPath('data.snapshot.lines.0.rule_id', 'organization-night-hybrid')
            ->assertJsonPath('data.snapshot.lines.0.rule_source', 'organization');

        $this->assertSame($issued->json('data.id'), $corrected->json('data.supersedes_statement_id'));
        $this->assertDatabaseCount('shift_pay_monthly_statements', 2);
    }

    public function test_monthly_salary_statement_keeps_base_salary_when_no_premium_rule_matches(): void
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
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'salary-premium-profile-001'])
            ->assertCreated();

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [[
                'id' => 'day-shift-premium',
                'employment_type' => 'salaried',
                'day_category' => 'regularWeekday',
                'shift_type_id' => 'day',
                'assignment_purpose' => 'premiumDuty',
                'treatment' => 'additionalPay',
                'fixed_amount' => '500.0000',
                'active' => true,
            ]],
        ], $this->auth('member-token'))->assertOk();

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'salary-premium-work-001'],
        )->assertCreated()->json('data');
        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'salary-premium-statement-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '30000.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.line_type', 'monthly_base_salary');
    }

    public function test_per_task_statement_uses_only_manager_accepted_task_units(): void
    {
        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => 'E001',
            'employment_relationship' => 'employee',
            'employment_term' => 'permanent',
            'compensation_basis' => 'per_task',
            'shift_pay_rule_classification' => 'dailyPaid',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '250.0000',
            'effective_from' => '2026-11-01',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'task-compensation-profile-001'])
            ->assertCreated();

        $confirmationPath = "/api/v1/organizations/{$organizationId}/work-confirmations";
        $this->postJson(
            $confirmationPath,
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'task-work-missing-evidence-001'],
        )->assertUnprocessable();
        $this->postJson(
            $confirmationPath,
            array_merge($this->confirmationPayload(), ['task_units' => '5.50']),
            $this->auth('member-token') + ['Idempotency-Key' => 'task-work-missing-description-001'],
        )->assertUnprocessable();

        $confirmation = $this->postJson(
            $confirmationPath,
            array_merge($this->confirmationPayload(), [
                'task_description' => 'Prepare and verify imaging reports',
                'task_units' => '5.50',
            ]),
            $this->auth('member-token') + ['Idempotency-Key' => 'task-work-confirmation-001'],
        )->assertCreated()
            ->assertJsonPath('data.task_units', '5.50')
            ->assertJsonPath('data.accepted_task_units', null)
            ->json('data');

        $this->postJson(
            $confirmationPath,
            array_merge($this->confirmationPayload(), [
                'task_description' => 'Prepare and verify imaging reports',
                'task_units' => '5.00',
            ]),
            $this->auth('member-token') + ['Idempotency-Key' => 'task-work-confirmation-001'],
        )->assertConflict();

        $approvePath = "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve";
        $this->postJson($approvePath, [], $this->auth('owner-token'))->assertUnprocessable();
        $this->postJson(
            $approvePath,
            ['accepted_task_units' => '5.75'],
            $this->auth('owner-token'),
        )->assertUnprocessable();

        $this->postJson(
            $approvePath,
            ['accepted_task_units' => '3.50'],
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.accepted_task_units', '3.50')
            ->assertJsonPath('data.status', 'approved');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/shift-pay/statements",
            ['employee_id' => 'E001', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'task-statement-2026-11-001'],
        )->assertCreated()
            ->assertJsonPath('data.total_amount', '875.0000')
            ->assertJsonPath('data.line_count', 1)
            ->assertJsonPath('data.snapshot.lines.0.line_type', 'accepted_task')
            ->assertJsonPath('data.snapshot.lines.0.task_description', 'Prepare and verify imaging reports')
            ->assertJsonPath('data.snapshot.lines.0.reported_task_units', '5.50')
            ->assertJsonPath('data.snapshot.lines.0.accepted_task_units', '3.50')
            ->assertJsonPath('data.snapshot.lines.0.base_task_rate', '250.0000')
            ->assertJsonPath('data.snapshot.lines.0.amount', '875.0000');
    }

    public function test_assignment_bound_shift_pay_calculation_holds_shared_locks_on_approved_source_evidence(): void
    {
        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->markTestSkipped('Shared-row lock SQL is verified by the MySQL 8.4 compatibility suite.');
        }

        $organizationId = $this->createOrganizationWithMember();
        $this->configureSchedule($organizationId);

        $confirmation = $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations",
            $this->confirmationPayload(),
            $this->auth('member-token') + ['Idempotency-Key' => 'locked-evidence-confirmation-001'],
        )->assertCreated()->json('data');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/work-confirmations/{$confirmation['id']}/approve",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 0,
            'organization_id' => $organizationId,
        ], $this->auth('member-token'))->assertOk();

        DB::connection()->flushQueryLog();
        DB::connection()->enableQueryLog();
        try {
            $this->postJson('/api/v1/shift-pay/calculations', [
                'date' => '2026-11-28',
                'employment_type' => 'dailyPaid',
                'shift_type_id' => 'night',
                'hours' => 8,
                'location' => 'Ward A',
                'work_confirmation_id' => $confirmation['id'],
            ], $this->auth('member-token') + [
                'Idempotency-Key' => 'locked-evidence-calculation-001',
            ])->assertCreated();
            $queries = DB::connection()->getQueryLog();
        } finally {
            DB::connection()->disableQueryLog();
        }

        $tables = [
            'shift_work_confirmations',
            'organization_schedule_links',
            'schedule_records',
        ];
        foreach ($tables as $table) {
            $hasSharedLock = collect($queries)->contains(function (array $query) use ($table): bool {
                $sql = strtolower($query['query']);
                $readsTable = str_contains($sql, 'from `'.$table.'`') ||
                    str_contains($sql, 'from '.$table.' ');
                $hasLock = str_contains($sql, 'lock in share mode') ||
                    preg_match('/\\bfor share\\b/i', $sql) === 1;

                return $readsTable && $hasLock;
            });
            $this->assertTrue(
                $hasSharedLock,
                "Assignment-bound calculation must hold a shared lock while reading {$table}.",
            );
        }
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

    private function linkSchedule(string $organizationId, string $employeeId = 'E001', ?string $additionalDate = null): void
    {
        $absent = $this->getJson('/api/v1/schedules/ward-november', $this->auth('owner-token'))
            ->assertOk()->json('revision');
        $this->putJson('/api/v1/schedules/ward-november', [
            'expected_revision' => $absent,
            'schedule' => $this->schedulePayload($employeeId, $additionalDate),
        ], $this->auth('owner-token'))->assertCreated();

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/schedules/ward-november/link",
            [],
            $this->auth('owner-token'),
        )->assertCreated();
    }

    private function schedulePayload(string $employeeId = 'E001', ?string $additionalDate = null): array
    {
        $assignments = [
            ['employeeId' => 'employee-1', 'shiftTypeId' => 'night', 'location' => 'Ward A'],
            ['employeeId' => 'employee-2', 'shiftTypeId' => 'night', 'location' => 'Ward A'],
            ['employeeId' => 'employee-1', 'shiftTypeId' => 'day', 'location' => 'Ward A'],
            ['employeeId' => 'employee-2', 'shiftTypeId' => 'day', 'location' => 'Ward A'],
        ];
        $months = [[
            'month' => '2026-11-01T00:00:00.000',
            'days' => [
                ['date' => '2026-11-28T00:00:00.000', 'assignments' => $assignments],
                ['date' => '2026-11-30T00:00:00.000', 'assignments' => $assignments],
            ],
        ]];
        if ($additionalDate !== null) {
            $futureMonth = (new \DateTimeImmutable($additionalDate, new \DateTimeZone('Asia/Bangkok')))
                ->modify('first day of this month')
                ->format('Y-m-d\T00:00:00.000');
            $futureDay = ['date' => $additionalDate.'T00:00:00.000', 'assignments' => $assignments];
            if ($futureMonth === $months[0]['month']) {
                $months[0]['days'][] = $futureDay;
            } else {
                $months[] = ['month' => $futureMonth, 'days' => [$futureDay]];
            }
        }

        return [
            'format' => 'shift-tools.canonical-schedule',
            'version' => 1,
            'schedule' => [
                'id' => 'ward-november',
                'name' => 'November roster',
                'departments' => [],
                'employees' => [
                    ['id' => 'employee-1', 'employeeCode' => 'E001', 'firstName' => 'Anan', 'lastName' => 'Sukjai', 'nickname' => ''],
                    ['id' => 'employee-2', 'employeeCode' => 'EMP-OWNER', 'firstName' => 'Owner', 'lastName' => 'Person', 'nickname' => ''],
                ],
                'shiftTypes' => [
                    ['id' => 'night', 'code' => 'N', 'name' => 'Night', 'startTimeMicroseconds' => 28_800_000_000,
                        'endTimeMicroseconds' => 57_600_000_000, 'workingHours' => 8],
                    ['id' => 'day', 'code' => 'D', 'name' => 'Day', 'startTimeMicroseconds' => 28_800_000_000,
                        'endTimeMicroseconds' => 57_600_000_000, 'workingHours' => 8],
                ],
                'months' => $months,
            ],
        ];
    }

    private function futureRosterDate(): string
    {
        return (new \DateTimeImmutable('now', new \DateTimeZone('Asia/Bangkok')))
            ->modify('+1 day')
            ->format('Y-m-d');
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
