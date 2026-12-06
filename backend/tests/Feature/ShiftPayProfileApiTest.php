<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftPayProfileApiTest extends TestCase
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

    public function test_personal_profile_is_persisted_and_defaults_to_explicit_personal_mode(): void
    {
        $this->getJson('/api/v1/shift-pay/profile', $this->auth('owner-token'))
            ->assertOk()->assertJsonPath('data.mode', 'personal')
            ->assertJsonPath('data.personal_rules', []);

        $rule = $this->rule('personal-night', 700);
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal', 'expected_version' => 0, 'currency_code' => 'THB',
            'personal_rules' => [$rule],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.mode', 'personal')
            ->assertJsonPath('data.personal_rules.0.id', 'personal-night');

        $this->assertDatabaseHas('user_shift_pay_profiles', [
            'user_id' => DB::table('users')->where('email', 'owner@example.com')->value('id'),
            'mode' => 'personal', 'currency_code' => 'THB',
        ]);
    }

    public function test_personal_rule_updates_reject_stale_versions_without_overwriting_newer_rules(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$this->rule('personal-v1', 700)],
        ], $this->auth('owner-token'))->assertOk()->assertJsonPath('data.version', 1);

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$this->rule('personal-stale', 800)],
        ], $this->auth('owner-token'))->assertStatus(409);

        $this->getJson('/api/v1/shift-pay/profile', $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.personal_rules.0.id', 'personal-v1');
    }

    public function test_organization_rule_updates_reject_stale_versions_without_overwriting_newer_rules(): void
    {
        $organization = $this->organization();
        $path = "/api/v1/organizations/{$organization['id']}/shift-pay-rules";

        $this->putJson($path, [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-v1', 900)],
            'weekly_days_off' => [6, 7],
            'date_overrides' => ['2026-12-05' => 'officialHoliday'],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.weekly_days_off', [6, 7])
            ->assertJsonPath('data.date_overrides.2026-12-05', 'officialHoliday');

        $this->putJson($path, [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-stale', 1000)],
        ], $this->auth('owner-token'))->assertStatus(409);

        $this->getJson($path, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.rules.0.id', 'organization-v1')
            ->assertJsonPath('data.weekly_days_off', [6, 7])
            ->assertJsonPath('data.date_overrides.2026-12-05', 'officialHoliday');
    }

    public function test_hybrid_profile_resolves_organization_scope_and_returns_separate_sources(): void
    {
        $organization = $this->organization();
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid', 'expected_version' => 0, 'organization_id' => $organization['id'],
            'hybrid_priority' => 'requireSelection',
            'personal_rules' => [$this->rule('personal-night', 700)],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.mode', 'hybrid')
            ->assertJsonPath('data.organization_id', $organization['id'])
            ->assertJsonPath('data.personal_rules.0.id', 'personal-night');

        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0, 'currency_code' => 'THB', 'rules' => [$this->rule('org-night', 900)],
            'weekly_days_off' => [7],
            'date_overrides' => ['2026-12-25' => 'festival'],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.rules.0.id', 'org-night');

        $this->getJson('/api/v1/shift-pay/profile', $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.organization_rules.0.id', 'org-night')
            ->assertJsonPath('data.organization_weekly_days_off', [7])
            ->assertJsonPath('data.organization_date_overrides.2026-12-25', 'festival');
    }

    public function test_organization_date_overrides_reject_invalid_calendar_dates(): void
    {
        $organization = $this->organization();
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [],
            'date_overrides' => ['2026-02-30' => 'officialHoliday'],
        ], $this->auth('owner-token'))->assertUnprocessable();
    }

    public function test_only_owner_or_admin_can_change_organization_shift_pay_rules(): void
    {
        $organization = $this->organization();
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => DB::table('users')->where('email', 'member@example.com')->value('id'),
            'employee_id' => 'EMP-MEMBER', 'role' => 'staff', 'status' => 'active',
            'created_at' => now(), 'updated_at' => now(),
        ]);

        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'rules' => [$this->rule('org-night', 900)],
        ], $this->auth('member-token'))->assertForbidden();
        $this->getJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", $this->auth('outsider-token'))
            ->assertForbidden();
    }

    public function test_personal_rules_reject_duplicate_ids_and_missing_amounts(): void
    {
        $rule = $this->rule('duplicate', 100);
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal', 'expected_version' => 0, 'personal_rules' => [$rule, $rule],
        ], $this->auth('owner-token'))->assertUnprocessable();

        unset($rule['fixed_amount']);
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal', 'expected_version' => 0, 'personal_rules' => [$rule],
        ], $this->auth('owner-token'))->assertUnprocessable();
    }

    public function test_additional_pay_rules_reject_both_fixed_and_hourly_rates(): void
    {
        $rule = $this->rule('ambiguous-rate', 500);
        $rule['hourly_rate'] = 250;

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$rule],
        ], $this->auth('owner-token'))->assertUnprocessable();
    }

    public function test_compensatory_time_rules_require_explicit_weekdays(): void
    {
        $rule = $this->rule('compensatory-night', 0);
        $rule['treatment'] = 'compensatoryTime';
        $rule['compensates_shift_type_id'] = 'morning';

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$rule],
        ], $this->auth('owner-token'))->assertUnprocessable();
    }

    public function test_profile_cannot_select_an_organization_without_active_membership(): void
    {
        $organization = $this->organization();
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization', 'expected_version' => 0, 'organization_id' => $organization['id'],
        ], $this->auth('outsider-token'))->assertForbidden();
    }

    public function test_revoked_member_cannot_read_or_reselect_organization_shift_pay_profile(): void
    {
        $organization = $this->organization();
        $memberId = DB::table('users')
            ->where('email', 'member@example.com')
            ->value('id');

        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => $memberId,
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $organizationRulesPath = "/api/v1/organizations/{$organization['id']}/shift-pay-rules";
        $this->putJson($organizationRulesPath, [
            'expected_version' => 0,
            'rules' => [$this->rule('confidential-organization-rule', 950)],
        ], $this->auth('owner-token'))->assertOk();

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
        ], $this->auth('member-token'))->assertOk()
            ->assertJsonPath('data.organization_rules.0.id', 'confidential-organization-rule');

        $this->getJson('/api/v1/shift-pay/profile', $this->auth('member-token'))
            ->assertOk()
            ->assertJsonPath('data.organization_id', $organization['id'])
            ->assertJsonPath('data.organization_rules.0.id', 'confidential-organization-rule');

        $this->deleteJson(
            "/api/v1/organizations/{$organization['id']}/members/{$memberId}",
            [],
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data.status', 'inactive');

        $this->getJson('/api/v1/shift-pay/profile', $this->auth('member-token'))
            ->assertForbidden();
        $this->getJson($organizationRulesPath, $this->auth('member-token'))
            ->assertForbidden();
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 1,
            'organization_id' => $organization['id'],
        ], $this->auth('member-token'))->assertForbidden();

        $this->assertDatabaseHas('organization_memberships', [
            'organization_id' => $organization['id'],
            'user_id' => $memberId,
            'status' => 'inactive',
        ]);
        $this->assertDatabaseHas('user_shift_pay_profiles', [
            'user_id' => $memberId,
            'mode' => 'organization',
            'organization_id' => $organization['id'],
            'version' => 1,
        ]);
        $this->assertDatabaseHas('organization_shift_pay_profiles', [
            'organization_id' => $organization['id'],
            'rules' => json_encode([$this->rule('confidential-organization-rule', 950)]),
        ]);
    }

    private function organization(): array
    {
        return $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
    }

    private function rule(string $id, float $amount): array
    {
        return [
            'id' => $id, 'employment_type' => 'dailyPaid',
            'day_category' => 'regularWeekday', 'shift_type_id' => 'night',
            'fixed_amount' => $amount, 'active' => true,
        ];
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
