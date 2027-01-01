<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ConfigurationDocumentApiTest extends TestCase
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

    public function test_personal_configuration_is_persisted_and_each_change_creates_an_immutable_revision(): void
    {
        $path = '/api/v1/configuration/roster.shift-labels';
        $this->getJson($path, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.version', 0)
            ->assertJsonPath('data.payload', null);

        $firstPayload = ['labels' => [['source' => 'P4 เช้า', 'shift_type_id' => 'morning-p4']]];
        $this->putJson($path, [
            'expected_version' => 0,
            'schema_version' => 1,
            'payload' => $firstPayload,
            'effective_from' => '2026-12-01',
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.payload.labels.0.source', 'P4 เช้า');

        $secondPayload = ['labels' => [['source' => 'P4 เช้า', 'shift_type_id' => 'morning-p4-v2']]];
        $this->putJson($path, [
            'expected_version' => 1,
            'payload' => $secondPayload,
            'effective_from' => '2027-01-01',
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.payload.labels.0.shift_type_id', 'morning-p4-v2');

        $this->putJson($path, [
            'expected_version' => 1,
            'payload' => ['labels' => []],
        ], $this->auth('owner-token'))->assertStatus(409);

        $this->getJson($path, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.payload.labels.0.shift_type_id', 'morning-p4-v2');

        $this->getJson($path.'/revisions', $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('data.1.version', 1)
            ->assertJsonPath('data.1.payload.labels.0.shift_type_id', 'morning-p4')
            ->assertJsonPath('data.0.previous_payload.labels.0.shift_type_id', 'morning-p4');

        $userId = DB::table('users')->where('email', 'owner@example.com')->value('id');
        $this->assertDatabaseHas('configuration_documents', [
            'scope_type' => 'personal',
            'scope_id' => (string) $userId,
            'config_key' => 'roster.shift-labels',
            'version' => 2,
        ]);
        $this->assertDatabaseCount('configuration_document_revisions', 2);
    }

    public function test_organization_configuration_is_readable_by_members_but_writable_only_by_owner_or_admin(): void
    {
        $organization = $this->organization();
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
        $path = "/api/v1/organizations/{$organization['id']}/configuration/shift.defaults";

        $this->putJson($path, [
            'expected_version' => 0,
            'payload' => ['time_zone' => 'Asia/Bangkok'],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.version', 1);

        $this->getJson($path, $this->auth('member-token'))
            ->assertOk()
            ->assertJsonPath('data.payload.time_zone', 'Asia/Bangkok');

        $this->putJson($path, [
            'expected_version' => 1,
            'payload' => [
                'time_zone' => 'Asia/Bangkok',
                'week_starts_on' => 'monday',
            ],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.version', 2);

        $revisionsPath = $path.'/revisions';
        $this->getJson($revisionsPath.'?limit=1', $this->auth('member-token'))
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.version', 2)
            ->assertJsonPath('meta.has_more', true)
            ->assertJsonPath('meta.next_before_version', 2);
        $this->getJson(
            $revisionsPath.'?limit=1&before_version=2',
            $this->auth('member-token'),
        )->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.version', 1)
            ->assertJsonPath('meta.has_more', false);
        $this->getJson($revisionsPath, $this->auth('outsider-token'))
            ->assertForbidden();

        $this->putJson($path, [
            'expected_version' => 1,
            'payload' => ['time_zone' => 'UTC'],
        ], $this->auth('member-token'))->assertForbidden();

        $this->getJson($path, $this->auth('outsider-token'))->assertForbidden();

        $this->getJson($path, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.payload.time_zone', 'Asia/Bangkok');
    }

    public function test_revoked_organization_admin_cannot_read_write_or_list_configuration_revisions(): void
    {
        $organization = $this->organization();
        $memberId = DB::table('users')->where('email', 'member@example.com')->value('id');
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'],
            'user_id' => $memberId,
            'employee_id' => 'EMP-ADMIN',
            'role' => 'admin',
            'status' => 'active',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        $path = "/api/v1/organizations/{$organization['id']}/configuration/shift.defaults";

        $this->putJson($path, [
            'expected_version' => 0,
            'payload' => ['time_zone' => 'Asia/Bangkok'],
        ], $this->auth('owner-token'))->assertOk()
            ->assertJsonPath('data.version', 1);

        $this->getJson($path, $this->auth('member-token'))
            ->assertOk()
            ->assertJsonPath('data.payload.time_zone', 'Asia/Bangkok');

        DB::table('organization_memberships')
            ->where('organization_id', $organization['id'])
            ->where('user_id', $memberId)
            ->update(['status' => 'revoked', 'updated_at' => now()]);

        $this->getJson($path, $this->auth('member-token'))->assertForbidden();
        $this->getJson($path.'/revisions', $this->auth('member-token'))->assertForbidden();
        $this->putJson($path, [
            'expected_version' => 1,
            'payload' => ['time_zone' => 'UTC'],
        ], $this->auth('member-token'))->assertForbidden();

        $this->getJson($path, $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonPath('data.version', 1)
            ->assertJsonPath('data.payload.time_zone', 'Asia/Bangkok');
        $this->assertDatabaseCount('configuration_document_revisions', 1);
    }

    public function test_configuration_rejects_invalid_effective_intervals_and_oversized_payloads(): void
    {
        $path = '/api/v1/configuration/shift.policy';
        $this->putJson($path, [
            'expected_version' => 0,
            'payload' => ['enabled' => true],
            'effective_from' => '2027-02-01',
            'effective_to' => '2027-01-01',
        ], $this->auth('owner-token'))->assertUnprocessable();

        $this->putJson($path, [
            'expected_version' => 0,
            'payload' => ['value' => str_repeat('x', 70000)],
        ], $this->auth('owner-token'))->assertUnprocessable();

        $this->assertDatabaseCount('configuration_documents', 0);
        $this->assertDatabaseCount('configuration_document_revisions', 0);
    }

    public function test_configuration_revision_history_can_be_read_without_truncating_older_audit_entries(): void
    {
        $path = '/api/v1/configuration/roster.audit-history';
        for ($version = 0; $version < 5; $version++) {
            $this->putJson($path, [
                'expected_version' => $version,
                'payload' => ['revision' => $version + 1],
            ], $this->auth('owner-token'))->assertOk()
                ->assertJsonPath('data.version', $version + 1);
        }

        $firstPage = $this->getJson($path.'/revisions?limit=2', $this->auth('owner-token'))
            ->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('data.0.version', 5)
            ->assertJsonPath('data.1.version', 4)
            ->assertJsonPath('meta.has_more', true)
            ->assertJsonPath('meta.next_before_version', 4);

        $secondPage = $this->getJson(
            $path.'/revisions?limit=2&before_version=4',
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('data.0.version', 3)
            ->assertJsonPath('data.1.version', 2)
            ->assertJsonPath('meta.has_more', true)
            ->assertJsonPath('meta.next_before_version', 2);

        $thirdPage = $this->getJson(
            $path.'/revisions?limit=2&before_version=2',
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.version', 1)
            ->assertJsonPath('meta.has_more', false)
            ->assertJsonPath('meta.next_before_version', null);

        $actorId = (string) DB::table('users')->where('email', 'owner@example.com')->value('id');
        $this->assertSame($actorId, $firstPage->json('data.0.actor_user_id'));
        $this->assertNotEmpty($firstPage->json('data.0.created_at'));
        $this->getJson($path.'/revisions?limit=101', $this->auth('owner-token'))
            ->assertUnprocessable();
    }

    private function organization(): array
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
