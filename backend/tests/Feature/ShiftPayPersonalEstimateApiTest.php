<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftPayPersonalEstimateApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'owner-token' => ['sub' => 'google-owner', 'email' => 'owner@example.com', 'email_verified' => true, 'name' => 'Owner'],
            'outsider-token' => ['sub' => 'google-outsider', 'email' => 'outsider@example.com', 'email_verified' => true, 'name' => 'Outsider'],
        ]));
        foreach (['owner-token', 'outsider-token'] as $token) {
            $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
        }
    }

    public function test_personal_per_shift_estimate_is_idempotent_immutable_and_owner_scoped(): void
    {
        $profileId = $this->createProfile();
        $payload = [
            'profile_id' => $profileId,
            'period' => '2026-11',
            'work_items' => [
                ['date' => '2026-11-03', 'shift_type_id' => 'morning'],
                ['date' => '2026-11-04', 'shift_type_id' => 'night', 'units' => '1.5000'],
            ],
        ];
        $path = '/api/v1/shift-pay/personal-estimates';
        $first = $this->postJson($path, $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-estimate-001',
        ])->assertCreated()
            ->assertJsonPath('data.status', 'estimate')
            ->assertJsonPath('data.total_amount', '2125.0000')
            ->assertJsonPath('data.snapshot.not_payroll_statement', true)
            ->assertJsonPath('data.snapshot.organization_approval', false)
            ->assertJsonPath('data.snapshot.work_evidence', 'self_reported_unverified')
            ->assertJsonPath('data.snapshot.lines.0.amount', '850.0000')
            ->assertJsonPath('data.snapshot.lines.1.amount', '1275.0000');

        $estimateId = $first->json('data.id');
        $this->postJson($path, $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-estimate-001',
        ])->assertOk()->assertJsonPath('data.id', $estimateId);

        $changed = $payload;
        $changed['work_items'][1]['units'] = '2.0000';
        $this->postJson($path, $changed, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-estimate-001',
        ])->assertConflict();

        $this->createProfile(['base_amount' => '900.0000']);
        $storedSnapshot = DB::table('shift_pay_personal_estimates')
            ->where('id', $estimateId)
            ->value('estimate_snapshot');
        $this->assertSame(
            '2125.0000',
            json_decode($storedSnapshot, true, 512, JSON_THROW_ON_ERROR)['total_amount'],
        );

        $this->getJson($path.'?period=2026-11', $this->auth('owner-token'))
            ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $estimateId);
        $this->getJson($path, $this->auth('outsider-token'))->assertOk()->assertJsonCount(0, 'data');
        $this->postJson($path, $payload, $this->auth('outsider-token') + [
            'Idempotency-Key' => 'outsider-cannot-use-profile',
        ])->assertNotFound();
        $this->assertDatabaseCount('shift_pay_personal_estimates', 1);
    }

    public function test_hourly_daily_and_per_task_estimates_use_only_self_reported_units(): void
    {
        $cases = [
            ['basis' => 'hourly', 'rate' => '125.0000', 'item' => ['date' => '2026-11-05', 'actual_hours' => '7.50'], 'expected' => '937.5000'],
            ['basis' => 'daily', 'rate' => '500.0000', 'item' => ['date' => '2026-11-06', 'units' => '1.2500'], 'expected' => '625.0000'],
            ['basis' => 'per_task', 'rate' => '10.0000', 'item' => ['date' => '2026-11-07', 'units' => '12.5000', 'task_description' => 'ตรวจเอกสาร'], 'expected' => '125.0000'],
        ];
        foreach ($cases as $index => $case) {
            $profileId = $this->createProfile([
                'compensation_basis' => $case['basis'],
                'base_amount' => $case['rate'],
            ]);
            $response = $this->postJson('/api/v1/shift-pay/personal-estimates', [
                'profile_id' => $profileId,
                'period' => '2026-11',
                'work_items' => [$case['item']],
            ], $this->auth('owner-token') + [
                'Idempotency-Key' => 'personal-estimate-basis-'.$index,
            ])->assertCreated()
                ->assertJsonPath('data.total_amount', $case['expected'])
                ->assertJsonPath('data.snapshot.work_evidence', 'self_reported_unverified');
            $this->assertSame($case['expected'], $response->json('data.snapshot.lines.0.amount'));
        }
    }

    public function test_monthly_salary_estimate_requires_full_month_effective_profile_and_never_prorates(): void
    {
        $profileId = $this->createProfile([
            'compensation_basis' => 'monthly_salary',
            'base_amount' => '35000.0000',
            'effective_from' => '2026-11-01',
            'effective_to' => '2026-11-30',
        ]);
        $this->postJson('/api/v1/shift-pay/personal-estimates', [
            'profile_id' => $profileId,
            'period' => '2026-11',
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-salary-estimate-001',
        ])->assertCreated()
            ->assertJsonPath('data.total_amount', '35000.0000')
            ->assertJsonPath('data.snapshot.lines.0.prorated', false)
            ->assertJsonPath('data.snapshot.limitations.0', 'self_reported_inputs_are_not_independently_verified');

        $partialProfileId = $this->createProfile([
            'compensation_basis' => 'monthly_salary',
            'base_amount' => '35000.0000',
            'effective_from' => '2026-11-15',
            'effective_to' => '2026-11-30',
        ]);
        $this->postJson('/api/v1/shift-pay/personal-estimates', [
            'profile_id' => $partialProfileId,
            'period' => '2026-11',
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-salary-estimate-partial-001',
        ])->assertUnprocessable();
    }

    public function test_organization_owned_compensation_profile_cannot_be_used_for_a_personal_estimate(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Organization Payroll',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
        $response = $this->postJson('/api/v1/shift-pay/employment-profiles', [
            'organization_id' => $organization['id'],
            'employee_id' => 'EMP-OWNER',
            'employment_relationship' => 'employee',
            'employment_term' => 'ongoing',
            'compensation_basis' => 'per_shift',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '850.0000',
            'effective_from' => '2026-11-01',
            'effective_to' => '2026-11-30',
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-profile-for-estimate-001',
        ])->assertCreated();
        $organizationProfileId = $response->json('data.id');

        $this->postJson('/api/v1/shift-pay/personal-estimates', [
            'profile_id' => $organizationProfileId,
            'period' => '2026-11',
            'work_items' => [
                ['date' => '2026-11-03'],
            ],
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-profile-cannot-be-personal-estimate',
        ])->assertNotFound();

        $this->assertDatabaseCount('shift_pay_personal_estimates', 0);
    }

    public function test_personal_estimates_reject_missing_evidence_out_of_period_and_missing_idempotency(): void
    {
        $profileId = $this->createProfile(['compensation_basis' => 'hourly']);
        $path = '/api/v1/shift-pay/personal-estimates';
        $this->postJson($path, [
            'profile_id' => $profileId,
            'period' => '2026-11',
            'work_items' => [['date' => '2026-11-01']],
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'hourly-missing-hours-001',
        ])->assertUnprocessable();

        $this->postJson($path, [
            'profile_id' => $profileId,
            'period' => '2026-11',
            'work_items' => [['date' => '2026-12-01', 'actual_hours' => '8.00']],
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'outside-period-001',
        ])->assertUnprocessable();

        $this->postJson($path, [
            'profile_id' => $profileId,
            'period' => '2026-11',
            'work_items' => [['date' => '2026-11-01', 'actual_hours' => '8.00']],
        ], $this->auth('owner-token'))->assertUnprocessable()
            ->assertJsonPath('error.code', 'idempotency_key_required');

        $this->assertDatabaseCount('shift_pay_personal_estimates', 0);
    }

    private function createProfile(array $overrides = []): string
    {
        $payload = array_replace([
            'employee_id' => 'EMP-OWNER',
            'employment_relationship' => 'personal',
            'employment_term' => 'ongoing',
            'compensation_basis' => 'per_shift',
            'payment_frequency' => 'monthly',
            'currency_code' => 'THB',
            'base_amount' => '850.0000',
            'effective_from' => '2026-11-01',
            'effective_to' => '2026-11-30',
        ], $overrides);
        $key = 'personal-profile-'.count(DB::table('employee_compensation_profiles')->get()).'-'.str_replace('_', '-', $payload['compensation_basis']);
        $response = $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => $key,
        ])->assertCreated();

        return (string) $response->json('data.id');
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
