<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftPayPersonalStatementApiTest extends TestCase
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

    public function test_personal_statement_issues_from_one_owned_estimate_and_is_immutable_and_idempotent(): void
    {
        $profileId = $this->createProfile();
        $estimateId = $this->createEstimate($profileId, 'estimate-statement-source-001', '2.0000');
        $path = '/api/v1/shift-pay/personal-statements';
        $headers = $this->auth('owner-token') + ['Idempotency-Key' => 'personal-statement-issue-001'];

        $first = $this->postJson($path, ['estimate_id' => $estimateId], $headers)
            ->assertCreated()
            ->assertJsonPath('data.status', 'issued')
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.total_amount', '1700.0000')
            ->assertJsonPath('data.snapshot.kind', 'personal_shift_pay_statement')
            ->assertJsonPath('data.snapshot.document_type', 'personal_only')
            ->assertJsonPath('data.snapshot.not_payroll_statement', true)
            ->assertJsonPath('data.snapshot.organization_approval', false)
            ->assertJsonPath('data.snapshot.work_evidence', 'self_reported_unverified')
            ->assertJsonPath('data.snapshot.source_estimate_id', $estimateId);

        $statementId = $first->json('data.id');
        $this->postJson($path, ['estimate_id' => $estimateId], $headers)
            ->assertOk()->assertJsonPath('data.id', $statementId);

        $this->postJson($path, ['estimate_id' => $estimateId], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-duplicate-estimate',
        ])->assertConflict();

        $this->getJson($path.'?period=2026-11', $this->auth('owner-token'))
            ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $statementId);
        $this->getJson($path.'/'.$statementId, $this->auth('owner-token'))
            ->assertOk()->assertJsonPath('data.id', $statementId);
        $this->getJson($path.'/'.$statementId, $this->auth('outsider-token'))->assertNotFound();
        $this->getJson($path, $this->auth('outsider-token'))->assertOk()->assertJsonCount(0, 'data');
        $this->postJson($path, ['estimate_id' => $estimateId], $this->auth('outsider-token') + [
            'Idempotency-Key' => 'outsider-personal-statement',
        ])->assertNotFound();

        $stored = DB::table('shift_pay_personal_statements')->where('id', $statementId)->first();
        $this->assertSame($profileId, $stored->profile_id);
        $this->assertSame($estimateId, $stored->estimate_id);
        $this->assertDatabaseCount('shift_pay_personal_statements', 1);
        $this->assertDatabaseCount('shift_pay_personal_estimates', 1);
    }

    public function test_personal_statement_correction_appends_a_new_version_and_preserves_original_snapshot(): void
    {
        $profileId = $this->createProfile();
        $firstEstimateId = $this->createEstimate($profileId, 'estimate-statement-original', '1.0000');
        $replacementEstimateId = $this->createEstimate($profileId, 'estimate-statement-replacement', '2.0000');

        $first = $this->postJson('/api/v1/shift-pay/personal-statements', [
            'estimate_id' => $firstEstimateId,
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-original',
        ])->assertCreated();
        $firstId = $first->json('data.id');
        $originalSnapshot = DB::table('shift_pay_personal_statements')
            ->where('id', $firstId)->value('statement_snapshot');

        $correctionPath = '/api/v1/shift-pay/personal-statements/'.$firstId.'/corrections';
        $headers = $this->auth('owner-token') + ['Idempotency-Key' => 'personal-statement-correction-001'];
        $corrected = $this->postJson($correctionPath, [
            'estimate_id' => $replacementEstimateId,
            'reason' => 'Corrected self-reported work units',
        ], $headers)->assertCreated()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.supersedes_statement_id', $firstId)
            ->assertJsonPath('data.correction_reason', 'Corrected self-reported work units')
            ->assertJsonPath('data.total_amount', '1700.0000')
            ->assertJsonPath('data.snapshot.source_estimate_id', $replacementEstimateId);

        $secondId = $corrected->json('data.id');
        $this->postJson($correctionPath, [
            'estimate_id' => $replacementEstimateId,
            'reason' => 'Corrected self-reported work units',
        ], $headers)->assertOk()->assertJsonPath('data.id', $secondId);

        $this->assertSame(
            $originalSnapshot,
            DB::table('shift_pay_personal_statements')->where('id', $firstId)->value('statement_snapshot'),
        );
        $this->assertDatabaseHas('shift_pay_personal_statements', [
            'id' => $firstId,
            'version' => 1,
            'status' => 'issued',
        ]);
        $this->assertDatabaseHas('shift_pay_personal_statements', [
            'id' => $secondId,
            'version' => 2,
            'supersedes_statement_id' => $firstId,
        ]);

        $this->postJson($correctionPath, [
            'estimate_id' => $replacementEstimateId,
            'reason' => 'Attempt to correct an obsolete version',
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-obsolete-parent',
        ])->assertConflict();
        $this->assertDatabaseCount('shift_pay_personal_statements', 2);
    }

    public function test_one_profile_cannot_issue_two_initial_statements_for_the_same_month(): void
    {
        $profileId = $this->createProfile();
        $firstEstimateId = $this->createEstimate($profileId, 'estimate-single-statement-1', '1.0000');
        $secondEstimateId = $this->createEstimate($profileId, 'estimate-single-statement-2', '2.0000');
        $path = '/api/v1/shift-pay/personal-statements';

        $this->postJson($path, ['estimate_id' => $firstEstimateId], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-single-month',
        ])->assertCreated();

        $this->postJson($path, ['estimate_id' => $secondEstimateId], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-single-month',
        ])->assertConflict();
        $this->postJson($path, ['estimate_id' => $secondEstimateId], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-second-initial',
        ])->assertConflict();

        $this->assertDatabaseCount('shift_pay_personal_statements', 1);
    }

    public function test_one_user_can_issue_separate_same_month_statements_for_distinct_personal_profiles(): void
    {
        $firstProfileId = $this->createProfile();
        $secondProfileId = $this->createProfile(['base_amount' => '900.0000']);
        $firstEstimateId = $this->createEstimate($firstProfileId, 'estimate-distinct-profile-1', '1.0000');
        $secondEstimateId = $this->createEstimate($secondProfileId, 'estimate-distinct-profile-2', '1.0000');

        $first = $this->postJson('/api/v1/shift-pay/personal-statements', [
            'estimate_id' => $firstEstimateId,
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-distinct-profile-1',
        ])->assertCreated();

        $second = $this->postJson('/api/v1/shift-pay/personal-statements', [
            'estimate_id' => $secondEstimateId,
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-distinct-profile-2',
        ])->assertCreated();

        $this->assertNotSame($first->json('data.id'), $second->json('data.id'));
        $this->assertSame($firstProfileId, DB::table('shift_pay_personal_statements')->where('id', $first->json('data.id'))->value('profile_id'));
        $this->assertSame($secondProfileId, DB::table('shift_pay_personal_statements')->where('id', $second->json('data.id'))->value('profile_id'));
        $this->assertDatabaseCount('shift_pay_personal_statements', 2);
    }

    public function test_personal_statement_rejects_foreign_estimates_missing_idempotency_and_invalid_corrections(): void
    {
        $profileId = $this->createProfile();
        $estimateId = $this->createEstimate($profileId, 'estimate-statement-invalid-001', '1.0000');
        $path = '/api/v1/shift-pay/personal-statements';

        $this->postJson($path, ['estimate_id' => $estimateId], $this->auth('owner-token'))
            ->assertUnprocessable();
        $this->postJson($path, ['estimate_id' => $estimateId], $this->auth('outsider-token') + [
            'Idempotency-Key' => 'foreign-estimate-statement',
        ])->assertNotFound();

        $issued = $this->postJson($path, ['estimate_id' => $estimateId], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-for-correction',
        ])->assertCreated();
        $statementId = $issued->json('data.id');

        $otherProfileId = $this->createProfile(['base_amount' => '900.0000']);
        $otherEstimateId = $this->createEstimate($otherProfileId, 'estimate-statement-other-profile', '1.0000');
        $this->postJson($path.'/'.$statementId.'/corrections', [
            'estimate_id' => $otherEstimateId,
            'reason' => 'Wrong profile',
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-wrong-profile',
        ])->assertUnprocessable();

        $this->postJson($path.'/'.$statementId.'/corrections', [
            'estimate_id' => $estimateId,
            'reason' => 'Reuse original estimate',
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-reuse-estimate',
        ])->assertConflict();

        $this->postJson($path.'/'.$statementId.'/corrections', [
            'estimate_id' => $otherEstimateId,
            'reason' => 'Outsider correction',
        ], $this->auth('outsider-token') + [
            'Idempotency-Key' => 'outsider-personal-statement-correction',
        ])->assertNotFound();

        $this->assertDatabaseCount('shift_pay_personal_statements', 1);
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
        $response = $this->postJson('/api/v1/shift-pay/employment-profiles', $payload, $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-statement-profile-'.count(DB::table('employee_compensation_profiles')->get()),
        ])->assertCreated();

        return (string) $response->json('data.id');
    }

    private function createEstimate(string $profileId, string $key, string $units): string
    {
        $response = $this->postJson('/api/v1/shift-pay/personal-estimates', [
            'profile_id' => $profileId,
            'period' => '2026-11',
            'work_items' => [['date' => '2026-11-03', 'units' => $units]],
        ], $this->auth('owner-token') + [
            'Idempotency-Key' => $key,
        ])->assertCreated();

        return (string) $response->json('data.id');
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
