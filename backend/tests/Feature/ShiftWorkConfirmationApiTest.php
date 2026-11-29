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
