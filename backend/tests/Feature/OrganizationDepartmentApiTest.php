<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class OrganizationDepartmentApiTest extends TestCase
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
                'admin-token' => [
                    'sub' => 'google-admin',
                    'email' => 'admin@example.com',
                    'email_verified' => true,
                    'name' => 'Admin',
                ],
            ]),
        );
    }

    public function test_manager_can_create_department_assign_member_and_archive_it_with_audit(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('member-token'))->assertOk();

        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Department Governance',
            'slug' => 'department-governance',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
        $organizationId = $organization['id'];

        $department = $this->postJson(
            "/api/v1/organizations/{$organizationId}/departments",
            ['code' => 'RAD', 'name' => 'Radiology'],
            $this->auth('owner-token'),
        )->assertCreated()
            ->assertJsonPath('data.organization_id', $organizationId)
            ->assertJsonPath('data.code', 'RAD')
            ->assertJsonPath('data.is_active', true)
            ->json('data');
        $departmentId = $department['id'];

        $this->postJson("/api/v1/organizations/{$organizationId}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();

        $memberId = (string) DB::table('users')
            ->where('email', 'member@example.com')
            ->value('id');

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/members/{$memberId}/department",
            ['department_id' => $departmentId],
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.department_id', $departmentId)
            ->assertJsonPath('data.department_code', 'RAD');

        $this->assertDatabaseHas('organization_memberships', [
            'organization_id' => $organizationId,
            'user_id' => $memberId,
            'department_id' => $departmentId,
        ]);
        $this->assertDatabaseHas('organization_membership_audit_events', [
            'organization_id' => $organizationId,
            'subject_user_id' => $memberId,
            'action' => 'department_changed',
        ]);
        $this->getJson(
            "/api/v1/organizations/{$organizationId}/membership-audit",
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonFragment(['action' => 'department_changed'])
            ->assertJsonFragment(['department_id' => $departmentId]);

        $this->getJson(
            "/api/v1/organizations/{$organizationId}/members",
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.0.department_id', $departmentId)
            ->assertJsonPath('data.0.department_code', 'RAD')
            ->assertJsonPath('data.0.department_name', 'Radiology')
            ->assertJsonPath('data.0.department_is_active', true);

        $this->getJson(
            "/api/v1/organizations/{$organizationId}/departments",
            $this->auth('member-token'),
        )->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $departmentId);

        $this->patchJson(
            "/api/v1/organizations/{$organizationId}/departments/{$departmentId}",
            ['is_active' => false],
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data.is_active', false);

        $this->getJson(
            "/api/v1/organizations/{$organizationId}/departments",
            $this->auth('owner-token'),
        )->assertOk()->assertJsonCount(0, 'data');
        $this->getJson(
            "/api/v1/organizations/{$organizationId}/members",
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.0.department_id', $departmentId)
            ->assertJsonPath('data.0.department_name', 'Radiology')
            ->assertJsonPath('data.0.department_is_active', false);

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/members/{$memberId}/department",
            ['department_id' => $departmentId],
            $this->auth('owner-token'),
        )->assertUnprocessable()
            ->assertJsonPath('error.code', 'department_not_available');

        $this->assertDatabaseHas('organization_department_audit_events', [
            'organization_id' => $organizationId,
            'department_id' => $departmentId,
            'action' => 'created',
        ]);
        $this->assertDatabaseHas('organization_department_audit_events', [
            'organization_id' => $organizationId,
            'department_id' => $departmentId,
            'action' => 'updated',
        ]);
    }

    public function test_department_from_another_organization_cannot_be_assigned_to_member(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('member-token'))->assertOk();

        $firstOrganization = $this->postJson('/api/v1/organizations', [
            'name' => 'First Organization',
            'slug' => 'first-department-organization',
            'employee_id' => 'EMP-OWNER-1',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
        $secondOrganization = $this->postJson('/api/v1/organizations', [
            'name' => 'Second Organization',
            'slug' => 'second-department-organization',
            'employee_id' => 'EMP-OWNER-2',
        ], $this->auth('owner-token'))->assertCreated()->json('data');

        $foreignDepartment = $this->postJson(
            "/api/v1/organizations/{$secondOrganization['id']}/departments",
            ['code' => 'ER', 'name' => 'Emergency'],
            $this->auth('owner-token'),
        )->assertCreated()->json('data');

        $this->postJson("/api/v1/organizations/{$firstOrganization['id']}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();

        $memberId = (string) DB::table('users')
            ->where('email', 'member@example.com')
            ->value('id');

        $this->putJson(
            "/api/v1/organizations/{$firstOrganization['id']}/members/{$memberId}/department",
            ['department_id' => $foreignDepartment['id']],
            $this->auth('owner-token'),
        )->assertUnprocessable()
            ->assertJsonPath('error.code', 'department_not_available');

        try {
            DB::table('organization_memberships')
                ->where('organization_id', $firstOrganization['id'])
                ->where('user_id', $memberId)
                ->update(['department_id' => $foreignDepartment['id']]);
            $this->fail('The database must reject a department owned by another organization.');
        } catch (QueryException) {
            $this->assertDatabaseHas('organization_memberships', [
                'organization_id' => $firstOrganization['id'],
                'user_id' => $memberId,
                'department_id' => null,
            ]);
        }

        $this->assertDatabaseHas('organization_memberships', [
            'organization_id' => $firstOrganization['id'],
            'user_id' => $memberId,
            'department_id' => null,
        ]);
        $this->assertDatabaseMissing('organization_membership_audit_events', [
            'organization_id' => $firstOrganization['id'],
            'subject_user_id' => $memberId,
            'action' => 'department_changed',
        ]);
    }

    public function test_non_manager_cannot_create_or_assign_departments_and_outsider_cannot_list_them(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('member-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('outsider-token'))->assertOk();

        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Department Permissions',
            'slug' => 'department-permissions',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
        $organizationId = $organization['id'];

        $this->postJson("/api/v1/organizations/{$organizationId}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();

        $memberId = (string) DB::table('users')
            ->where('email', 'member@example.com')
            ->value('id');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/departments",
            ['code' => 'ER', 'name' => 'Emergency'],
            $this->auth('member-token'),
        )->assertForbidden();

        $this->getJson(
            "/api/v1/organizations/{$organizationId}/departments",
            $this->auth('outsider-token'),
        )->assertForbidden();

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/members/{$memberId}/department",
            ['department_id' => null],
            $this->auth('member-token'),
        )->assertForbidden();

        $this->assertDatabaseCount('organization_departments', 0);
    }

    public function test_revoked_admin_cannot_create_update_or_assign_organization_departments(): void
    {
        foreach (['owner-token', 'member-token', 'admin-token'] as $token) {
            $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
        }

        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Department Revocation',
            'slug' => 'department-revocation',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('owner-token'))->assertCreated()->json('data');
        $organizationId = $organization['id'];

        $this->postJson("/api/v1/organizations/{$organizationId}/members", [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('owner-token'))->assertCreated();
        $this->postJson("/api/v1/organizations/{$organizationId}/members", [
            'email' => 'admin@example.com',
            'employee_id' => 'EMP-ADMIN',
            'role' => 'admin',
        ], $this->auth('owner-token'))->assertCreated();

        $memberId = (string) DB::table('users')
            ->where('email', 'member@example.com')
            ->value('id');
        $adminId = (string) DB::table('users')
            ->where('email', 'admin@example.com')
            ->value('id');

        $department = $this->postJson(
            "/api/v1/organizations/{$organizationId}/departments",
            ['code' => 'RAD', 'name' => 'Radiology'],
            $this->auth('owner-token'),
        )->assertCreated()->json('data');

        $this->deleteJson(
            "/api/v1/organizations/{$organizationId}/members/{$adminId}",
            [],
            $this->auth('owner-token'),
        )->assertOk()->assertJsonPath('data.status', 'inactive');

        $this->postJson(
            "/api/v1/organizations/{$organizationId}/departments",
            ['code' => 'ER', 'name' => 'Emergency'],
            $this->auth('admin-token'),
        )->assertForbidden();

        $this->patchJson(
            "/api/v1/organizations/{$organizationId}/departments/{$department['id']}",
            ['name' => 'Renamed Radiology', 'is_active' => false],
            $this->auth('admin-token'),
        )->assertForbidden();

        $this->putJson(
            "/api/v1/organizations/{$organizationId}/members/{$memberId}/department",
            ['department_id' => $department['id']],
            $this->auth('admin-token'),
        )->assertForbidden();

        $this->assertDatabaseCount('organization_departments', 1);
        $this->assertDatabaseHas('organization_departments', [
            'id' => $department['id'],
            'organization_id' => $organizationId,
            'code' => 'RAD',
            'name' => 'Radiology',
            'is_active' => true,
        ]);
        $this->assertDatabaseHas('organization_memberships', [
            'organization_id' => $organizationId,
            'user_id' => $memberId,
            'department_id' => null,
            'status' => 'active',
        ]);
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
