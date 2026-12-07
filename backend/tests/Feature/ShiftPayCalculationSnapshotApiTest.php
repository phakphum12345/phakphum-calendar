<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftPayCalculationSnapshotApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'owner-token' => ['sub' => 'google-owner', 'email' => 'owner@example.com', 'email_verified' => true, 'name' => 'Owner'],
            'outsider-token' => ['sub' => 'google-outsider', 'email' => 'outsider@example.com', 'email_verified' => true, 'name' => 'Outsider'],
            'member-token' => ['sub' => 'google-member', 'email' => 'member@example.com', 'email_verified' => true, 'name' => 'Member'],
        ]));
        foreach (['owner-token', 'outsider-token', 'member-token'] as $token) {
            $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
        }
    }

    public function test_snapshot_history_is_cursor_paginated_and_private_to_its_owner(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$this->rule('night', 700)],
        ], $this->auth('owner-token'))->assertOk();
        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'history-list-001',
        ])->assertCreated();

        $this->getJson('/api/v1/shift-pay/snapshots?limit=10', $this->auth('owner-token'))
            ->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.result.amount', 700);
        $this->getJson('/api/v1/shift-pay/snapshots', $this->auth('outsider-token'))
            ->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_revoked_member_cannot_create_organization_shift_pay_calculation_snapshot(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Surgery',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->postJson("/api/v1/organizations/{$organization['id']}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
        ], $this->auth('member-token'))->assertOk();

        $memberId = DB::table('users')->where('email', 'member@example.com')->value('id');
        $this->deleteJson(
            "/api/v1/organizations/{$organization['id']}/members/{$memberId}",
            [],
            $this->auth('owner-token'),
        )->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('member-token') + [
            'Idempotency-Key' => 'revoked-organization-calculation-001',
        ])->assertForbidden();

        $this->assertDatabaseCount('shift_pay_calculation_snapshots', 0);
    }

    public function test_personal_calculation_is_snapshotted_and_remains_unchanged_after_rule_edit(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'currency_code' => 'THB',
            'decimal_places' => 2,
            'personal_rules' => [$this->rule('night', 700)],
        ], $this->auth('owner-token'))->assertOk();

        $response = $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'personal-snapshot-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'calculated')
            ->assertJsonPath('data.result.amount', 700)
            ->assertJsonPath('data.engine_version', '1.0.0')
            ->assertJsonPath('data.result.source', 'personal')
            ->assertJsonPath('data.rule.id', 'night');

        $snapshotId = $response->json('data.id');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 1,
            'personal_rules' => [$this->rule('night', 950)],
        ], $this->auth('owner-token'))->assertOk();

        $stored = DB::table('shift_pay_calculation_snapshots')->where('id', $snapshotId)->first();
        $this->assertEquals(700, json_decode($stored->result_snapshot, true)['amount']);
        $this->getJson("/api/v1/shift-pay/snapshots/{$snapshotId}", $this->auth('owner-token'))
            ->assertOk()->assertJsonPath('data.result.amount', 700);
        $this->getJson("/api/v1/shift-pay/snapshots/{$snapshotId}", $this->auth('outsider-token'))
            ->assertNotFound();
    }

    public function test_organization_mode_uses_only_organization_rules(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Surgery', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'personal_rules' => [$this->rule('personal-night', 700)],
        ], $this->auth('owner-token'))->assertOk();
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-night', 875)],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-only-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.source', 'organization')
            ->assertJsonPath('data.result.amount', 875)
            ->assertJsonPath('data.rule.id', 'organization-night');
    }

    public function test_calculation_uses_persisted_organization_weekly_days_and_date_overrides(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Outpatient', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
        ], $this->auth('owner-token'))->assertOk();

        $festival = $this->rule('festival-night', 1100);
        $festival['day_category'] = 'festival';
        $weeklyDayOff = $this->rule('weekly-off-night', 900);
        $weeklyDayOff['day_category'] = 'weeklyDayOff';
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [$festival, $weeklyDayOff],
            'weekly_days_off' => [3],
            'date_overrides' => ['2026-11-24' => 'festival'],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-date-override-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.day_category', 'festival')
            ->assertJsonPath('data.result.amount', 1100);

        $weeklyInput = $this->input();
        $weeklyInput['date'] = '2026-11-25';
        $this->postJson('/api/v1/shift-pay/calculations', $weeklyInput, $this->auth('owner-token') + [
            'Idempotency-Key' => 'organization-weekly-day-off-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.day_category', 'weeklyDayOff')
            ->assertJsonPath('data.result.amount', 900);
    }

    public function test_hybrid_require_selection_never_returns_or_adds_candidate_amounts(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'hybrid_priority' => 'requireSelection',
            'personal_rules' => [$this->rule('personal-night', 700)],
        ], $this->auth('owner-token'))->assertOk();

        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-night', 900)],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'hybrid-unresolved-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'source_selection_required')
            ->assertJsonPath('data.result.amount', null)
            ->assertJsonPath('data.result.source', null)
            ->assertJsonPath('data.rule', null);
    }

    public function test_hybrid_priority_selects_one_source_and_does_not_sum_amounts(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Emergency', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'hybrid_priority' => 'organizationFirst',
            'personal_rules' => [$this->rule('personal-night', 700)],
        ], $this->auth('owner-token'))->assertOk();
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-night', 900)],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'hybrid-org-first-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.source', 'organization')
            ->assertJsonPath('data.result.amount', 900)
            ->assertJsonPath('data.rule.id', 'organization-night');
    }

    public function test_hybrid_personal_first_uses_personal_rule_without_combining_organization_amount(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Outpatient', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'hybrid_priority' => 'personalFirst',
            'personal_rules' => [$this->rule('personal-night', 650)],
        ], $this->auth('owner-token'))->assertOk();
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-night', 950)],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'hybrid-personal-first-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.source', 'personal')
            ->assertJsonPath('data.result.amount', 650)
            ->assertJsonPath('data.rule.id', 'personal-night');
    }

    public function test_missing_rule_is_not_silently_reported_as_zero_and_idempotency_is_enforced(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'no-rule-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'no_matching_rule')
            ->assertJsonPath('data.result.amount', null);

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'no-rule-001',
        ])->assertOk();

        $changed = $this->input();
        $changed['hours'] = 12;
        $this->postJson('/api/v1/shift-pay/calculations', $changed, $this->auth('owner-token') + [
            'Idempotency-Key' => 'no-rule-001',
        ])->assertConflict();
    }

    public function test_hourly_rate_multiplier_and_currency_precision_are_applied(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'currency_code' => 'THB',
            'decimal_places' => 2,
            'personal_rules' => [[
                'id' => 'hourly-night',
                'employment_type' => 'dailyPaid',
                'day_category' => 'regularWeekday',
                'shift_type_id' => 'night',
                'hourly_rate' => 100.125,
                'multiplier' => 1.5,
                'active' => true,
            ]],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'hourly-rate-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.amount', 1201.5)
            ->assertJsonPath('data.result.currency_code', 'THB');
    }

    public function test_decimal_half_up_rounding_matches_the_shared_currency_contract(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'currency_code' => 'THB',
            'decimal_places' => 2,
            'personal_rules' => [$this->rule('half-up-tie', 1.005)],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'rounding-half-up-tie-001',
        ])->assertCreated()->assertJsonPath('data.result.amount', 1.01);

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 1,
            'currency_code' => 'THB',
            'decimal_places' => 2,
            'personal_rules' => [$this->rule('below-half', 1.0049)],
        ], $this->auth('owner-token'))->assertOk();

        $belowHalf = $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'rounding-below-half-001',
        ])->assertCreated();
        $this->assertEquals(1.0, $belowHalf->json('data.result.amount'));

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 2,
            'currency_code' => 'THB',
            'decimal_places' => 2,
            'personal_rules' => [$this->rule('large-below-half', 987.0249999999999)],
        ], $this->auth('owner-token'))->assertOk();

        $largeBelowHalf = $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'rounding-large-below-half-001',
        ])->assertCreated();
        $this->assertEquals(987.02, $largeBelowHalf->json('data.result.amount'));
    }

    public function test_compensatory_time_records_zero_cash_and_compensated_shift_metadata(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [[
                'id' => 'comp-night',
                'employment_type' => 'dailyPaid',
                'day_category' => 'regularWeekday',
                'shift_type_id' => 'night',
                'treatment' => 'compensatoryTime',
                'compensates_shift_type_id' => 'morning',
                'compensatory_weekdays' => [2],
                'active' => true,
            ]],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'compensatory-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.amount', 0)
            ->assertJsonPath('data.result.is_compensatory_time', true)
            ->assertJsonPath('data.result.compensates_shift_type_id', 'morning');
    }

    public function test_date_override_precedes_weekly_day_off_classification(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [array_merge($this->rule('holiday-night', 1200), [
                'day_category' => 'officialHoliday',
            ])],
        ], $this->auth('owner-token'))->assertOk();

        $input = $this->input();
        $input['weekly_days_off'] = [2];
        $input['date_overrides'] = ['2026-11-24' => 'officialHoliday'];
        $this->postJson('/api/v1/shift-pay/calculations', $input, $this->auth('owner-token') + [
            'Idempotency-Key' => 'date-override-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.day_category', 'officialHoliday')
            ->assertJsonPath('data.result.amount', 1200);
    }

    public function test_equal_specificity_rules_are_reported_as_configuration_conflicts(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [
                $this->rule('night-a', 700),
                $this->rule('night-b', 900),
            ],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'ambiguous-rule-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'invalid_rule')
            ->assertJsonPath('data.result.error_code', 'ambiguous_rule')
            ->assertJsonPath('data.result.amount', null)
            ->assertJsonPath('data.result.conflicting_rule_ids.0', 'night-a')
            ->assertJsonPath('data.result.conflicting_rule_ids.1', 'night-b');
    }

    public function test_hybrid_priority_blocks_equal_specificity_conflict_in_the_selected_source(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Emergency', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'hybrid_priority' => 'organizationFirst',
            'personal_rules' => [$this->rule('personal-night', 650)],
        ], $this->auth('owner-token'))->assertOk();
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [
                $this->rule('organization-night-a', 850),
                $this->rule('organization-night-b', 950),
            ],
        ], $this->auth('owner-token'))->assertOk();

        $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'hybrid-org-conflict-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'invalid_rule')
            ->assertJsonPath('data.result.error_code', 'ambiguous_rule')
            ->assertJsonPath('data.result.source', 'organization')
            ->assertJsonPath('data.result.amount', null)
            ->assertJsonPath('data.rule', null)
            ->assertJsonPath('data.result.conflicting_rule_ids.0', 'organization-night-a')
            ->assertJsonPath('data.result.conflicting_rule_ids.1', 'organization-night-b');
    }

    public function test_hybrid_explicit_source_selection_only_blocks_conflicts_in_that_source(): void
    {
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'hybrid',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'hybrid_priority' => 'requireSelection',
            'personal_rules' => [
                $this->rule('personal-night-a', 650),
                $this->rule('personal-night-b', 750),
            ],
        ], $this->auth('owner-token'))->assertOk();
        $this->putJson("/api/v1/organizations/{$organization['id']}/shift-pay-rules", [
            'expected_version' => 0,
            'rules' => [$this->rule('organization-night', 900)],
        ], $this->auth('owner-token'))->assertOk();

        $input = $this->input();
        $input['selected_source'] = 'organization';
        $this->postJson('/api/v1/shift-pay/calculations', $input, $this->auth('owner-token') + [
            'Idempotency-Key' => 'hybrid-selected-org-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'calculated')
            ->assertJsonPath('data.result.source', 'organization')
            ->assertJsonPath('data.result.amount', 900)
            ->assertJsonPath('data.rule.id', 'organization-night')
            ->assertJsonPath('data.result.source_conflicts.personal.0', 'personal-night-a')
            ->assertJsonPath('data.result.source_conflicts.personal.1', 'personal-night-b');
    }

    public function test_rules_are_selected_only_inside_their_inclusive_effective_date_interval(): void
    {
        $rule = $this->rule('night-effective', 725);
        $rule['effective_from'] = '2026-11-24';
        $rule['effective_to'] = '2026-11-26';
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$rule],
        ], $this->auth('owner-token'))->assertOk();

        $inside = $this->input();
        $this->postJson('/api/v1/shift-pay/calculations', $inside, $this->auth('owner-token') + [
            'Idempotency-Key' => 'effective-rule-inside-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'calculated')
            ->assertJsonPath('data.result.amount', 725);

        $before = $this->input();
        $before['date'] = '2026-11-23';
        $this->postJson('/api/v1/shift-pay/calculations', $before, $this->auth('owner-token') + [
            'Idempotency-Key' => 'effective-rule-before-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'no_matching_rule')
            ->assertJsonPath('data.result.amount', null);

        $after = $this->input();
        $after['date'] = '2026-11-27';
        $this->postJson('/api/v1/shift-pay/calculations', $after, $this->auth('owner-token') + [
            'Idempotency-Key' => 'effective-rule-after-001',
        ])->assertCreated()
            ->assertJsonPath('data.result.status', 'no_matching_rule')
            ->assertJsonPath('data.result.amount', null);
    }

    public function test_rule_effective_interval_rejects_end_before_start(): void
    {
        $rule = $this->rule('night-invalid-interval', 725);
        $rule['effective_from'] = '2026-11-26';
        $rule['effective_to'] = '2026-11-24';
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$rule],
        ], $this->auth('owner-token'))->assertUnprocessable();
    }

    public function test_calculation_snapshot_can_be_bound_to_an_independently_approved_current_assignment(): void
    {
        $evidence = $this->createWorkConfirmation('approved');
        $response = $this->postJson(
            '/api/v1/shift-pay/calculations',
            $this->input() + ['work_confirmation_id' => $evidence['confirmation_id']],
            $this->auth('owner-token') + ['Idempotency-Key' => 'assignment-bound-snapshot-001'],
        )->assertCreated()
            ->assertJsonPath('data.assignment.work_confirmation_id', $evidence['confirmation_id'])
            ->assertJsonPath('data.assignment.assignment_id', $evidence['assignment_id'])
            ->assertJsonPath('data.assignment.schedule_id', $evidence['schedule_id'])
            ->assertJsonPath('data.assignment.employee_id', 'EMP-OWNER')
            ->assertJsonPath('data.assignment.roster_date', '2026-11-24');

        $snapshotId = $response->json('data.id');
        $stored = DB::table('shift_pay_calculation_snapshots')->where('id', $snapshotId)->first();
        $this->assertSame($evidence['confirmation_id'], $stored->work_confirmation_id);
        $this->assertSame($evidence['assignment_id'], $stored->assignment_id);
        $this->assertSame($evidence['fingerprint'], $stored->schedule_fingerprint);
    }

    public function test_pending_work_confirmation_cannot_be_bound_to_a_calculation_snapshot(): void
    {
        $evidence = $this->createWorkConfirmation('pending');
        $this->postJson(
            '/api/v1/shift-pay/calculations',
            $this->input() + ['work_confirmation_id' => $evidence['confirmation_id']],
            $this->auth('owner-token') + ['Idempotency-Key' => 'pending-assignment-snapshot-001'],
        )->assertUnprocessable();

        $this->assertDatabaseMissing('shift_pay_calculation_snapshots', [
            'work_confirmation_id' => $evidence['confirmation_id'],
        ]);
    }

    public function test_assignment_bound_calculation_rejects_a_stale_schedule_fingerprint(): void
    {
        $evidence = $this->createWorkConfirmation('approved');
        DB::table('schedule_records')
            ->where('schedule_id', $evidence['schedule_id'])
            ->update(['fingerprint' => hash('sha256', 'new-schedule-generation')]);

        $this->postJson(
            '/api/v1/shift-pay/calculations',
            $this->input() + ['work_confirmation_id' => $evidence['confirmation_id']],
            $this->auth('owner-token') + ['Idempotency-Key' => 'stale-assignment-snapshot-001'],
        )->assertStatus(409);
    }

    public function test_calculation_correction_history_links_immutable_snapshots_and_is_private(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$this->rule('night-correction', 700)],
        ], $this->auth('owner-token'))->assertOk();

        Carbon::setTestNow('2026-11-30 10:00:00');
        try {
            $original = $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
                'Idempotency-Key' => 'snapshot-correction-original-001',
            ])->assertCreated()->json('data');

            Carbon::setTestNow(Carbon::now()->addSeconds(2));
            $replacementInput = $this->input();
            $replacementInput['hours'] = 10;
            $replacement = $this->postJson('/api/v1/shift-pay/calculations', $replacementInput, $this->auth('owner-token') + [
                'Idempotency-Key' => 'snapshot-correction-replacement-001',
            ])->assertCreated()->json('data');
        } finally {
            Carbon::setTestNow();
        }

        $correctionPayload = [
            'replacement_snapshot_id' => $replacement['id'],
            'reason' => 'Corrected approved hours after source review.',
        ];
        $correctionHeaders = $this->auth('owner-token') + ['Idempotency-Key' => 'snapshot-correction-link-001'];
        $createdCorrection = $this->postJson('/api/v1/shift-pay/snapshots/'.$original['id'].'/corrections', $correctionPayload, $correctionHeaders)
            ->assertCreated()
            ->assertJsonPath('data.original_snapshot_id', $original['id'])
            ->assertJsonPath('data.replacement_snapshot_id', $replacement['id'])
            ->assertJsonPath('data.reason', 'Corrected approved hours after source review.')
            ->json('data');
        $this->postJson('/api/v1/shift-pay/snapshots/'.$original['id'].'/corrections', $correctionPayload, $correctionHeaders)
            ->assertCreated()->assertJsonPath('data.id', $createdCorrection['id']);
        $this->postJson('/api/v1/shift-pay/snapshots/'.$original['id'].'/corrections', [
            'replacement_snapshot_id' => $replacement['id'],
            'reason' => 'Different reason with reused key.',
        ], $correctionHeaders)->assertConflict();

        $this->assertDatabaseCount('shift_pay_calculation_corrections', 1);
        $this->assertDatabaseHas('shift_pay_calculation_snapshots', [
            'id' => $original['id'],
            'input_snapshot->hours' => 8,
        ]);
        $this->assertDatabaseHas('shift_pay_calculation_snapshots', [
            'id' => $replacement['id'],
            'input_snapshot->hours' => 10,
        ]);

        $this->getJson('/api/v1/shift-pay/snapshots/'.$original['id'].'/corrections', $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.original.id', $original['id'])
            ->assertJsonPath('data.0.replacement.id', $replacement['id']);
        $this->getJson('/api/v1/shift-pay/snapshots/'.$original['id'].'/corrections', $this->auth('outsider-token'))
            ->assertNotFound();
    }

    public function test_calculation_correction_rejects_self_replacement_and_changed_assignment_context(): void
    {
        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'personal',
            'expected_version' => 0,
            'personal_rules' => [$this->rule('night-correction', 700)],
        ], $this->auth('owner-token'))->assertOk();
        $snapshot = $this->postJson('/api/v1/shift-pay/calculations', $this->input(), $this->auth('owner-token') + [
            'Idempotency-Key' => 'snapshot-correction-self-001',
        ])->assertCreated()->json('data');

        $this->postJson('/api/v1/shift-pay/snapshots/'.$snapshot['id'].'/corrections', [
            'replacement_snapshot_id' => $snapshot['id'],
            'reason' => 'Attempted self replacement.',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'snapshot-correction-self-link-001'])
            ->assertUnprocessable();

        Carbon::setTestNow('2026-11-30 10:00:00');
        try {
            Carbon::setTestNow(Carbon::now()->addSeconds(2));
            $differentDateInput = $this->input();
            $differentDateInput['date'] = '2026-11-25';
            $differentDate = $this->postJson('/api/v1/shift-pay/calculations', $differentDateInput, $this->auth('owner-token') + [
                'Idempotency-Key' => 'snapshot-correction-different-date-001',
            ])->assertCreated()->json('data');
        } finally {
            Carbon::setTestNow();
        }
        $this->postJson('/api/v1/shift-pay/snapshots/'.$snapshot['id'].'/corrections', [
            'replacement_snapshot_id' => $differentDate['id'],
            'reason' => 'Cannot replace a different roster date.',
        ], $this->auth('owner-token') + ['Idempotency-Key' => 'snapshot-correction-different-date-link-001'])
            ->assertStatus(409);
        $this->assertDatabaseCount('shift_pay_calculation_corrections', 0);
    }

    private function createWorkConfirmation(string $status): array
    {
        $ownerId = DB::table('users')->orderBy('id')->value('id');
        $reviewerId = DB::table('users')->where('id', '<>', $ownerId)->value('id');
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Snapshot Evidence Organization',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $this->putJson('/api/v1/shift-pay/profile', [
            'mode' => 'organization',
            'expected_version' => 0,
            'organization_id' => $organization['id'],
            'personal_rules' => [],
        ], $this->auth('owner-token'))->assertOk();

        $scheduleId = 'snapshot-evidence-schedule';
        $fingerprint = hash('sha256', 'snapshot-evidence-schedule-v1');
        $confirmationId = (string) Str::uuid();
        $assignmentId = hash('sha256', 'snapshot-evidence-assignment');
        $now = now();
        DB::table('schedule_records')->insert([
            'owner_user_id' => $ownerId,
            'schedule_id' => $scheduleId,
            'generation' => 1,
            'state' => 'live',
            'schedule_payload' => null,
            'fingerprint' => $fingerprint,
            'created_at' => $now,
            'updated_at' => $now,
        ]);
        DB::table('organization_schedule_links')->insert([
            'id' => (string) Str::uuid(),
            'organization_id' => $organization['id'],
            'schedule_owner_user_id' => $ownerId,
            'schedule_id' => $scheduleId,
            'schedule_generation' => 1,
            'schedule_fingerprint' => $fingerprint,
            'linked_by_user_id' => $ownerId,
            'created_at' => $now,
            'updated_at' => $now,
        ]);
        DB::table('shift_work_confirmations')->insert([
            'id' => $confirmationId,
            'organization_id' => $organization['id'],
            'schedule_owner_user_id' => $ownerId,
            'schedule_id' => $scheduleId,
            'schedule_generation' => 1,
            'schedule_fingerprint' => $fingerprint,
            'assignment_id' => $assignmentId,
            'roster_date' => '2026-11-24',
            'employee_id' => 'EMP-OWNER',
            'shift_type_id' => 'night',
            'shift_code' => 'N',
            'location' => null,
            'status' => $status,
            'submitted_by_user_id' => $ownerId,
            'submitted_at' => $now->copy()->subDay(),
            'scheduled_end_at' => $now->copy()->subDay(),
            'reviewed_by_user_id' => $status === 'approved' ? $reviewerId : null,
            'reviewed_at' => $status === 'approved' ? $now : null,
            'review_reason' => null,
            'idempotency_key' => 'snapshot-evidence-'.$status,
            'request_hash' => hash('sha256', 'snapshot-evidence-'.$status),
            'created_at' => $now,
            'updated_at' => $now,
        ]);

        return [
            'confirmation_id' => $confirmationId,
            'assignment_id' => $assignmentId,
            'schedule_id' => $scheduleId,
            'fingerprint' => $fingerprint,
        ];
    }

    private function input(): array
    {
        return [
            'date' => '2026-11-24',
            'employment_type' => 'dailyPaid',
            'shift_type_id' => 'night',
            'hours' => 8,
            'assignment_purpose' => 'regularCoverage',
        ];
    }

    private function rule(string $id, float $amount): array
    {
        return [
            'id' => $id,
            'employment_type' => 'dailyPaid',
            'day_category' => 'regularWeekday',
            'shift_type_id' => 'night',
            'fixed_amount' => $amount,
            'active' => true,
        ];
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
