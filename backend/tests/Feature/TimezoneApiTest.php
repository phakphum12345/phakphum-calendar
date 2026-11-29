<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class TimezoneApiTest extends TestCase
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

    public function test_personal_timezone_is_unconfigured_until_explicitly_set(): void
    {
        $this->getJson('/api/v1/me/timezone', $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.timezone', null)
            ->assertJsonPath('data.configured', false);

        $this->putJson('/api/v1/me/timezone', [
            'timezone' => 'Asia/Bangkok',
        ], $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.timezone', 'Asia/Bangkok')
            ->assertJsonPath('data.configured', true);

        $this->assertDatabaseHas('users', [
            'email' => 'owner@example.com',
            'timezone' => 'Asia/Bangkok',
        ]);
    }

    public function test_personal_timezone_rejects_unknown_or_non_iana_values(): void
    {
        foreach (['Not/A_Timezone', 'UTC+07:00', ''] as $timezone) {
            $this->putJson('/api/v1/me/timezone', [
                'timezone' => $timezone,
            ], $this->auth('owner-token'))->assertUnprocessable();
        }

        $this->assertDatabaseHas('users', [
            'email' => 'owner@example.com',
            'timezone' => null,
        ]);
    }

    public function test_organization_roster_timezone_is_separate_and_visible_to_members(): void
    {
        $organization = $this->createOrganization();
        $memberId = DB::table('users')->where('email', 'member@example.com')->value('id');
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => $memberId,
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $url = "/api/v1/organizations/{$organization['id']}/roster-timezone";
        $this->getJson($url, $this->auth('member-token'))
            ->assertOk()
            ->assertJsonPath('data.roster_timezone', null)
            ->assertJsonPath('data.configured', false);

        $this->putJson($url, [
            'roster_timezone' => 'Asia/Bangkok',
        ], $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.roster_timezone', 'Asia/Bangkok')
            ->assertJsonPath('data.configured', true);

        $this->getJson($url, $this->auth('member-token'))
            ->assertOk()
            ->assertJsonPath('data.roster_timezone', 'Asia/Bangkok');

        $this->assertDatabaseHas('organizations', [
            'id' => $organization['id'],
            'roster_timezone' => 'Asia/Bangkok',
        ]);
    }

    public function test_only_organization_owner_or_admin_can_change_roster_timezone(): void
    {
        $organization = $this->createOrganization();
        $memberId = DB::table('users')->where('email', 'member@example.com')->value('id');
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => $memberId,
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $url = "/api/v1/organizations/{$organization['id']}/roster-timezone";
        $this->putJson($url, [
            'roster_timezone' => 'Asia/Bangkok',
        ], $this->auth('member-token'))->assertForbidden();

        $this->putJson($url, [
            'roster_timezone' => 'Asia/Bangkok',
        ], $this->auth('outsider-token'))->assertForbidden();

        $this->assertDatabaseHas('organizations', [
            'id' => $organization['id'],
            'roster_timezone' => null,
        ]);
    }

    public function test_organization_roster_timezone_rejects_invalid_values_without_overwriting_existing_value(): void
    {
        $organization = $this->createOrganization();
        DB::table('organizations')->where('id', $organization['id'])->update([
            'roster_timezone' => 'Asia/Bangkok',
        ]);
        $url = "/api/v1/organizations/{$organization['id']}/roster-timezone";

        $this->putJson($url, [
            'roster_timezone' => 'UTC+07:00',
        ], $this->auth('owner-token'))->assertUnprocessable();

        $this->assertDatabaseHas('organizations', [
            'id' => $organization['id'],
            'roster_timezone' => 'Asia/Bangkok',
        ]);
    }

    private function createOrganization(): array
    {
        return $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
