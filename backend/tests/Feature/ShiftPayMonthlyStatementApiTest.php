<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftPayMonthlyStatementApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $this->app->instance(
            GoogleIdentityTokenVerifier::class,
            new FakeGoogleIdentityTokenVerifier([
                'owner-token' => [
                    'sub' => 'google-owner',
                    'email' => 'owner@example.com',
                    'email_verified' => true,
                    'name' => 'Owner',
                ],
                'member-token' => [
                    'sub' => 'google-member',
                    'email' => 'member@example.com',
                    'email_verified' => true,
                    'name' => 'Member',
                ],
                'outsider-token' => [
                    'sub' => 'google-outsider',
                    'email' => 'outsider@example.com',
                    'email_verified' => true,
                    'name' => 'Outsider',
                ],
            ]),
        );

        foreach (['owner-token', 'member-token', 'outsider-token'] as $token) {
            $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
        }
    }

    public function test_owner_can_issue_an_idempotent_immutable_monthly_statement(): void
    {
        $organization = $this->organization();
        $this->createPerShiftProfile($organization['id'], 'EMP-OWNER');
        $path = "/api/v1/organizations/{$organization['id']}/shift-pay/statements";
        $headers = $this->auth('owner-token') + ['Idempotency-Key' => 'statement-november-2026'];

        $issued = $this->postJson($path, [
            'employee_id' => 'EMP-OWNER',
            'period' => '2026-11',
        ], $headers)->assertCreated()
            ->assertJsonPath('data.employee_id', 'EMP-OWNER')
            ->assertJsonPath('data.period_start', '2026-11-01')
            ->assertJsonPath('data.period_end', '2026-11-30')
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.status', 'issued')
            ->assertJsonPath('data.total_amount', '0.0000')
            ->assertJsonPath('data.snapshot.calculation_policy', 'approved_evidence_only_v1');

        $statementId = $issued->json('data.id');
        $this->assertDatabaseHas('shift_pay_monthly_statements', [
            'id' => $statementId,
            'organization_id' => $organization['id'],
            'employee_id' => 'EMP-OWNER',
            'version' => 1,
            'status' => 'issued',
        ]);

        $this->postJson($path, [
            'employee_id' => 'EMP-OWNER',
            'period' => '2026-11',
        ], $headers)->assertOk()
            ->assertJsonPath('data.id', $statementId)
            ->assertJsonPath('data.version', 1);

        $this->assertDatabaseCount('shift_pay_monthly_statements', 1);

        $this->postJson($path, [
            'employee_id' => 'EMP-OWNER',
            'period' => '2026-11',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'different-key'])
            ->assertStatus(409);

        $this->assertDatabaseCount('shift_pay_monthly_statements', 1);
    }

    public function test_statement_correction_appends_a_new_version_without_mutating_the_original(): void
    {
        $organization = $this->organization();
        $this->createPerShiftProfile($organization['id'], 'EMP-OWNER');
        $path = "/api/v1/organizations/{$organization['id']}/shift-pay/statements";
        $issued = $this->postJson($path, [
            'employee_id' => 'EMP-OWNER',
            'period' => '2026-11',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'statement-before-correction'])
            ->assertCreated();
        $originalId = $issued->json('data.id');
        $originalSnapshot = $issued->json('data.snapshot');

        $correctionPath = "{$path}/{$originalId}/corrections";
        $corrected = $this->postJson($correctionPath, [
            'reason' => 'ยืนยันการทบทวนรอบเดือน',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'statement-correction-v1'])
            ->assertCreated()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.supersedes_statement_id', $originalId)
            ->assertJsonPath('data.correction_reason', 'ยืนยันการทบทวนรอบเดือน');

        $replacementId = $corrected->json('data.id');
        $this->postJson($correctionPath, [
            'reason' => 'ยืนยันการทบทวนรอบเดือน',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'statement-correction-v1'])
            ->assertOk()
            ->assertJsonPath('data.id', $replacementId);

        $storedOriginal = DB::table('shift_pay_monthly_statements')
            ->where('id', $originalId)
            ->first();
        $this->assertNotNull($storedOriginal);
        $this->assertSame(1, (int) $storedOriginal->version);
        $this->assertNull($storedOriginal->supersedes_statement_id);
        $this->assertNull($storedOriginal->correction_reason);
        $this->assertSame(
            $originalSnapshot,
            json_decode($storedOriginal->statement_snapshot, true, 512, JSON_THROW_ON_ERROR),
        );
        $this->assertDatabaseHas('shift_pay_monthly_statements', [
            'id' => $replacementId,
            'version' => 2,
            'supersedes_statement_id' => $originalId,
            'correction_reason' => 'ยืนยันการทบทวนรอบเดือน',
        ]);
        $this->assertDatabaseCount('shift_pay_monthly_statements', 2);

        $this->postJson($correctionPath, [
            'reason' => 'attempt to correct a stale version',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'stale-statement-correction'])
            ->assertStatus(409);
    }

    public function test_employee_statement_history_is_derived_from_membership_not_query_parameters(): void
    {
        $organization = $this->organization();
        $this->createPerShiftProfile($organization['id'], 'EMP-OWNER');
        $this->postJson(
            "/api/v1/organizations/{$organization['id']}/shift-pay/statements",
            ['employee_id' => 'EMP-OWNER', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'owner-statement'],
        )->assertCreated();

        $this->postJson("/api/v1/organizations/{$organization['id']}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();

        $minePath = "/api/v1/organizations/{$organization['id']}/shift-pay/my-statements";
        $this->getJson("{$minePath}?period=2026-11&employee_id=EMP-OWNER", $this->auth('member-token'))
            ->assertOk()
            ->assertJsonCount(0, 'data');

        $this->getJson($minePath, $this->auth('outsider-token'))->assertForbidden();

        $this->postJson(
            "/api/v1/organizations/{$organization['id']}/shift-pay/statements",
            ['employee_id' => 'EMP-OWNER', 'period' => '2026-12'],
            $this->auth('member-token') + ['Idempotency-Key' => 'staff-cannot-issue'],
        )->assertForbidden();
    }

    public function test_statement_issuance_rejects_invalid_month_and_missing_idempotency_key(): void
    {
        $organization = $this->organization();
        $path = "/api/v1/organizations/{$organization['id']}/shift-pay/statements";

        $this->postJson($path, [
            'employee_id' => 'EMP-OWNER',
            'period' => '2026-13',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'invalid-period'])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'invalid_statement_period');

        $this->postJson($path, [
            'employee_id' => 'EMP-OWNER',
            'period' => '2026-11',
        ], $this->auth('owner-token'))
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'idempotency_key_required');

        $this->assertDatabaseCount('shift_pay_monthly_statements', 0);
    }

    public function test_revoked_employee_cannot_read_own_monthly_statements(): void
    {
        $organization = $this->organization();
        $this->postJson("/api/v1/organizations/{$organization['id']}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();

        $this->createPerShiftProfile($organization['id'], 'EMP-MEMBER');
        $this->postJson(
            "/api/v1/organizations/{$organization['id']}/shift-pay/statements",
            ['employee_id' => 'EMP-MEMBER', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'member-statement-before-revoke'],
        )->assertCreated();

        $memberId = DB::table('users')->where('email', 'member@example.com')->value('id');
        $this->deleteJson(
            "/api/v1/organizations/{$organization['id']}/members/{$memberId}",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->getJson(
            "/api/v1/organizations/{$organization['id']}/shift-pay/my-statements",
            $this->auth('member-token'),
        )->assertForbidden();
    }

    public function test_revoked_organization_admin_cannot_list_or_read_monthly_statements(): void
    {
        $organization = $this->organization();
        $adminId = DB::table('users')->where('email', 'member@example.com')->value('id');
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => $adminId,
            'employee_id' => 'EMP-MEMBER',
            'role' => 'admin',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $this->createPerShiftProfile($organization['id'], 'EMP-OWNER');
        $basePath = "/api/v1/organizations/{$organization['id']}/shift-pay/statements";
        $issued = $this->postJson(
            $basePath,
            ['employee_id' => 'EMP-OWNER', 'period' => '2026-11'],
            $this->auth('owner-token') + ['Idempotency-Key' => 'owner-statement-for-admin-read'],
        )->assertCreated();
        $statementId = $issued->json('data.id');

        $this->deleteJson(
            "/api/v1/organizations/{$organization['id']}/members/{$adminId}",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->getJson($basePath, $this->auth('member-token'))->assertForbidden();
        $this->getJson("{$basePath}/{$statementId}", $this->auth('member-token'))->assertForbidden();
    }

    private function organization(): array
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        DB::table('organizations')
            ->where('id', $organization['id'])
            ->update(['roster_timezone' => 'Asia/Bangkok']);

        return $organization;
    }

    private function createPerShiftProfile(string $organizationId, string $employeeId): void
    {
        $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organizationId,
            'employee_id' => $employeeId,
            'employment_relationship' => 'contractor',
            'employment_term' => 'ongoing',
            'compensation_basis' => 'per_shift',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '1000.0000',
            'effective_from' => '2026-11-01',
            'effective_to' => '2026-11-30',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'compensation-profile-'.$employeeId])
            ->assertCreated();
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
