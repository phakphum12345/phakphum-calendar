<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftPayEmploymentProfileApiTest extends TestCase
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

    public function test_personal_compensation_terms_are_versioned_idempotent_and_private(): void
    {
        $payload = $this->payload();
        $first = $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-terms-001',
        ])->assertCreated()
            ->assertJsonPath('data.employment_relationship', 'independent_contractor')
            ->assertJsonPath('data.compensation_basis', 'per_shift')
            ->assertJsonPath('data.pay_name', 'เวรดึก')
            ->assertJsonPath('data.shift_pay_rule_classification', 'dailyPaid')
            ->assertJsonPath('data.payment_frequency', 'monthly')
            ->assertJsonPath('data.version', 1);

        $profileId = $first->json('data.id');
        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-terms-001',
        ])->assertOk()->assertJsonPath('data.id', $profileId);

        $renamed = $payload;
        $renamed['pay_name'] = 'เวรเช้า';
        $this->postJson('/api/v1/shift-pay/employment-profiles', $renamed, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-terms-001',
        ])->assertConflict();

        $changed = $payload;
        $changed['base_amount'] = 950;
        $this->postJson('/api/v1/shift-pay/employment-profiles', $changed, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-terms-001',
        ])->assertConflict();

        $next = $this->postJson('/api/v1/shift-pay/employment-profiles', $changed, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-terms-002',
        ])->assertCreated()->assertJsonPath('data.version', 2);

        $this->getJson('/api/v1/shift-pay/employment-profiles?employee_id=EMP-OWNER', $this->auth('owner-token'))
            ->assertOk()->assertJsonCount(2, 'data')
            ->assertJsonPath('data.0.id', $next->json('data.id'));
        $this->assertSame('เวรดึก', $this->getJson('/api/v1/shift-pay/employment-profiles?employee_id=EMP-OWNER', $this->auth('owner-token'))->json('data.0.pay_name'));
        $this->getJson('/api/v1/shift-pay/employment-profiles/'.$profileId, $this->auth('outsider-token'))
            ->assertNotFound();

        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?employee_id=EMP-OWNER&date=2026-11-29',
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.id', $next->json('data.id'))
            ->assertJsonPath('data.version', 2);
            ->assertJsonPath('data.pay_name', 'เวรดึก');
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?employee_id=EMP-OWNER&date=2026-10-31',
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data', null);
        $this->getJson('/api/v1/shift-pay/employment-profiles', $this->auth('outsider-token'))
            ->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_organization_compensation_terms_require_owner_or_admin_and_are_tenant_scoped(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => DB::table('users')->where('email', 'member@example.com')->value('id'),
            'employee_id' => 'EMP-MEMBER', 'role' => 'staff', 'status' => 'active',
            'created_at' => now(), 'updated_at' => now(),
        ]);

        $payload = $this->payload();
        $payload['organization_id'] = $organization['id'];
        $payload['employee_id'] = 'EMP-NOT-A-MEMBER';
        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-unknown-employee-001',
        ])->assertUnprocessable();

        $payload['employee_id'] = 'EMP-MEMBER';
        $created = $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-terms-001',
        ])->assertCreated()
            ->assertJsonPath('data.organization_id', $organization['id'])
            ->assertJsonPath('data.pay_name', 'เวรดึก');

        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('member-token') + [
            'Idempotency-Key' => 'staff-cannot-write-001',
        ])->assertForbidden();
        $this->getJson('/api/v1/shift-pay/employment-profiles?organization_id='.$organization['id'], $this->auth('member-token'))
            ->assertForbidden();
        $this->getJson('/api/v1/shift-pay/employment-profiles/'.$created->json('data.id'), $this->auth('outsider-token'))
            ->assertForbidden();
        $this->getJson('/api/v1/shift-pay/employment-profiles?organization_id='.$organization['id'], $this->auth('owner-token'))
            ->assertOk()->assertJsonCount(1, 'data');
    }

    public function test_organization_compensation_profiles_and_effective_lookup_are_isolated_between_tenants(): void
    {
        $organizationA = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology A',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        DB::table('organization_memberships')->insert([
            'organization_id' => $organizationA['id'],
            'user_id' => DB::table('users')->where('email', 'member@example.com')->value('id'),
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $organizationB = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology B',
            'employee_id' => 'EMP-OTHER',
        ], $this->auth('other-owner-token'))->assertCreated()->json('data');

        $profileA = $this->payload();
        $profileA['organization_id'] = $organizationA['id'];
        $profileA['employee_id'] = 'EMP-MEMBER';
        $profileA = $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $profileA,
            $this->auth('owner-token') + ['Idempotency-Key' => 'tenant-a-profile-001'],
        )->assertCreated()->json('data');

        $profileB = $this->payload();
        $profileB['organization_id'] = $organizationB['id'];
        $profileB['employee_id'] = 'EMP-OTHER';
        $profileB = $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $profileB,
            $this->auth('other-owner-token') + ['Idempotency-Key' => 'tenant-b-profile-001'],
        )->assertCreated()->json('data');

        $this->getJson(
            '/api/v1/shift-pay/employment-profiles?organization_id='.$organizationA['id'],
            $this->auth('other-owner-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles?organization_id='.$organizationB['id'],
            $this->auth('owner-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/'.$profileA['id'],
            $this->auth('other-owner-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/'.$profileB['id'],
            $this->auth('owner-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?organization_id='.$organizationA['id'].'&employee_id=EMP-MEMBER&date=2026-11-29',
            $this->auth('other-owner-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?organization_id='.$organizationB['id'].'&employee_id=EMP-OTHER&date=2026-11-29',
            $this->auth('owner-token'),
        )->assertForbidden();

        $crossTenantWrite = $this->payload();
        $crossTenantWrite['organization_id'] = $organizationA['id'];
        $crossTenantWrite['employee_id'] = 'EMP-MEMBER';
        $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $crossTenantWrite,
            $this->auth('other-owner-token') + ['Idempotency-Key' => 'tenant-b-write-a-001'],
        )->assertForbidden();
    }

    public function test_monthly_salary_defaults_to_salary_rule_classification_without_changing_employment_relationship(): void
    {
        $payload = $this->payload();
        $payload['compensation_basis'] = 'monthly_salary';
        $payload['employment_relationship'] = 'independent_contractor';

        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'monthly-salary-rule-classification-001',
        ])->assertCreated()
            ->assertJsonPath('data.employment_relationship', 'independent_contractor')
            ->assertJsonPath('data.compensation_basis', 'monthly_salary')
            ->assertJsonPath('data.shift_pay_rule_classification', 'salaried');
    }

    public function test_compensation_basis_frequency_and_effective_dates_are_validated(): void
    {
        $payload = $this->payload();
        $payload['compensation_basis'] = 'commission';
        $payload['effective_to'] = '2026-01-01';
        $payload['shift_pay_rule_classification'] = 'contractor';

        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'invalid-terms-001',
        ])->assertUnprocessable();
    }

    public function test_revoked_organization_admin_cannot_read_or_replay_compensation_profiles(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => DB::table('users')->where('email', 'member@example.com')->value('id'),
            'employee_id' => 'EMP-MEMBER',
            'role' => 'admin',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $payload = $this->payload();
        $payload['organization_id'] = $organization['id'];
        $payload['employee_id'] = 'EMP-MEMBER';
        $created = $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $payload,
            $this->auth('member-token') + ['Idempotency-Key' => 'admin-profile-replay-after-revoke'],
        )->assertCreated();
        $profileId = $created->json('data.id');

        $memberId = DB::table('users')->where('email', 'member@example.com')->value('id');
        $this->deleteJson(
            "/api/v1/organizations/{$organization['id']}/members/{$memberId}",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->getJson(
            '/api/v1/shift-pay/employment-profiles?organization_id='.$organization['id'],
            $this->auth('member-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?organization_id='.$organization['id'].'&employee_id=EMP-MEMBER&date=2026-11-29',
            $this->auth('member-token'),
        )->assertForbidden();
        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/'.$profileId,
            $this->auth('member-token'),
        )->assertForbidden();
        $this->postJson(
            '/api/v1/shift-pay/employment-profiles',
            $payload,
            $this->auth('member-token') + ['Idempotency-Key' => 'admin-profile-replay-after-revoke'],
        )->assertForbidden();

        $this->assertDatabaseCount('employee_compensation_profiles', 1);
    }

    private function payload(): array
    {
        return [
            'employee_id' => 'EMP-OWNER',
            'pay_name' => 'เวรดึก',
            'employment_relationship' => 'independent_contractor',
            'employment_term' => 'project',
            'compensation_basis' => 'per_shift',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => 850,
            'effective_from' => '2026-11-01',
        ];
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
