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
        ]));
        foreach (['owner-token', 'member-token', 'outsider-token'] as $token) {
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
            ->assertJsonPath('data.work_time_arrangement', 'part_time')
            ->assertJsonPath('data.shift_pay_rule_classification', 'dailyPaid')
            ->assertJsonPath('data.payment_frequency', 'monthly')
            ->assertJsonPath('data.version', 1);

        $profileId = $first->json('data.id');
        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-terms-001',
        ])->assertOk()->assertJsonPath('data.id', $profileId);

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
        $this->getJson('/api/v1/shift-pay/employment-profiles/'.$profileId, $this->auth('outsider-token'))
            ->assertNotFound();

        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?employee_id=EMP-OWNER&date=2026-11-29',
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.id', $next->json('data.id'))
            ->assertJsonPath('data.version', 2);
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
        ])->assertCreated()->assertJsonPath('data.organization_id', $organization['id']);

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

    public function test_organization_effective_profile_is_manager_only_and_never_leaks_into_personal_scope(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Cardiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => DB::table('users')->where('email', 'member@example.com')->value('id'),
            'employee_id' => 'EMP-MEMBER', 'role' => 'staff', 'status' => 'active',
            'created_at' => now(), 'updated_at' => now(),
        ]);

        $payload = $this->payload();
        $payload['organization_id'] = $organization['id'];
        $payload['employee_id'] = 'EMP-MEMBER';
        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-effective-profile-001',
        ])->assertCreated();

        $effectivePath = '/api/v1/shift-pay/employment-profiles/effective?organization_id='
            .$organization['id'].'&employee_id=EMP-MEMBER&date=2026-11-29';

        $this->getJson($effectivePath, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.organization_id', $organization['id'])
            ->assertJsonPath('data.employee_id', 'EMP-MEMBER');

        $this->getJson($effectivePath, $this->auth('member-token'))->assertForbidden();
        $this->getJson($effectivePath, $this->auth('outsider-token'))->assertForbidden();

        $this->getJson(
            '/api/v1/shift-pay/employment-profiles/effective?employee_id=EMP-MEMBER&date=2026-11-29',
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data', null);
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

    public function test_legacy_client_omitting_work_time_arrangement_is_idempotent_with_new_default(): void
    {
        $legacyPayload = $this->payload();
        unset($legacyPayload['work_time_arrangement']);

        $created = $this->postJson('/api/v1/shift-pay/employment-profiles', $legacyPayload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'legacy-work-time-default-001',
        ])->assertCreated()
            ->assertJsonPath('data.work_time_arrangement', 'unspecified')
            ->json('data');

        $modernPayload = $legacyPayload;
        $modernPayload['work_time_arrangement'] = 'unspecified';
        $this->postJson('/api/v1/shift-pay/employment-profiles', $modernPayload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'legacy-work-time-default-001',
        ])->assertOk()
            ->assertJsonPath('data.id', $created['id']);

        $changedPayload = $legacyPayload;
        $changedPayload['work_time_arrangement'] = 'part_time';
        $this->postJson('/api/v1/shift-pay/employment-profiles', $changedPayload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'legacy-work-time-default-001',
        ])->assertConflict();
    }

    public function test_work_time_arrangement_is_validated_independently_from_employment_term(): void
    {
        $payload = $this->payload();
        $payload['employment_term'] = 'project';
        $payload['work_time_arrangement'] = 'split_shift';

        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'invalid-work-time-arrangement-001',
        ])->assertUnprocessable();

        $payload['work_time_arrangement'] = 'part_time';
        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'valid-work-time-arrangement-001',
        ])->assertCreated()
            ->assertJsonPath('data.employment_term', 'project')
            ->assertJsonPath('data.work_time_arrangement', 'part_time');
    }

    public function test_compensation_basis_frequency_and_effective_dates_are_validated(): void
    {
        $payload = $this->payload();
        $payload['compensation_basis'] = 'commission';
        $payload['work_time_arrangement'] = 'split_shift';
        $payload['effective_to'] = '2026-01-01';
        $payload['shift_pay_rule_classification'] = 'contractor';

        $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'invalid-terms-001',
        ])->assertUnprocessable();
    }

    private function payload(): array
    {
        return [
            'employee_id' => 'EMP-OWNER',
            'employment_relationship' => 'independent_contractor',
            'employment_term' => 'project',
            'work_time_arrangement' => 'part_time',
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
