<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class DocumentationFolderApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'alice-token' => ['sub' => 'google-alice', 'email' => 'alice@example.com', 'email_verified' => true, 'name' => 'Alice'],
            'bob-token' => ['sub' => 'google-bob', 'email' => 'bob@example.com', 'email_verified' => true, 'name' => 'Bob'],
            'member-token' => ['sub' => 'google-member', 'email' => 'member@example.com', 'email_verified' => true, 'name' => 'Member'],
        ]));
    }

    public function test_nested_tree_imported_documents_and_ancestor_rename_preserve_folder_identity(): void
    {
        $this->signIn('alice-token');
        $parent = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'clinical',
            'idempotency_key' => 'folder-clinical-create',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $child = $this->postJson('/api/v1/documentation/folders', [
            'parent_id' => $parent['id'],
            'name' => 'rosters',
            'idempotency_key' => 'folder-rosters-create',
        ], $this->auth('alice-token'))->assertCreated()->json('data');

        $document = $this->postJson('/api/v1/documentation', [
            'title' => 'Ward roster',
            'filename' => 'ward.md',
            'folder_path' => 'clinical/rosters',
            'content' => '# Ward roster',
        ], $this->auth('alice-token'))->assertCreated()->json('data');

        $tree = $this->getJson('/api/v1/documentation/tree?parent_id='.$child['id'], $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(1, 'data.documents')->json('data');
        $this->assertSame($document['id'], $tree['documents'][0]['id']);
        $this->assertSame($child['id'], $tree['parent']['id']);

        $renamed = $this->patchJson('/api/v1/documentation/folders/'.$parent['id'], [
            'expected_version' => 1,
            'name' => 'service',
            'idempotency_key' => 'folder-clinical-rename',
        ], $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame('service', $renamed['path']);
        $this->assertSame(2, $renamed['version']);

        $childTree = $this->getJson('/api/v1/documentation/tree?parent_id='.$child['id'], $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertSame('service/rosters', $childTree['parent']['path']);
        $this->assertSame('service/rosters', $childTree['documents'][0]['folder_path']);
        $childActivity = $this->getJson('/api/v1/documentation/folders/'.$child['id'].'/activity', $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertContains('path_rebased', array_column($childActivity, 'action'));

        $this->patchJson('/api/v1/documentation/folders/'.$parent['id'], [
            'expected_version' => 2,
            'parent_id' => $child['id'],
            'idempotency_key' => 'folder-cycle-attempt',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_folder_cycle');

        $moved = $this->patchJson('/api/v1/documentation/folders/'.$child['id'], [
            'expected_version' => 2,
            'parent_id' => null,
            'idempotency_key' => 'folder-rosters-move',
        ], $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame('rosters', $moved['path']);
        $this->getJson('/api/v1/documentation/tree?parent_id='.$child['id'], $this->auth('alice-token'))
            ->assertOk()->assertJsonPath('data.parent.path', 'rosters')
            ->assertJsonPath('data.documents.0.folder_path', 'rosters');

        $this->assertDatabaseHas('documentation_documents', [
            'id' => $document['id'],
            'folder_id' => $child['id'],
            'folder_path' => 'rosters',
        ]);
    }

    public function test_folder_idempotency_stale_versions_non_empty_delete_and_audit_history(): void
    {
        $this->signIn('alice-token');
        $payload = ['name' => 'notes', 'idempotency_key' => 'folder-create-idempotent'];
        $created = $this->postJson('/api/v1/documentation/folders', $payload, $this->auth('alice-token'))
            ->assertCreated()->json('data');
        $replayed = $this->postJson('/api/v1/documentation/folders', $payload, $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertSame($created['id'], $replayed['id']);

        $this->postJson('/api/v1/documentation/folders', [
            'name' => 'different',
            'idempotency_key' => 'folder-create-idempotent',
        ], $this->auth('alice-token'))->assertConflict()->assertJsonPath('error.code', 'idempotency_key_conflict');

        $this->postJson('/api/v1/documentation/folders', [
            'name' => 'NOTES',
            'idempotency_key' => 'folder-create-duplicate',
        ], $this->auth('alice-token'))->assertConflict()->assertJsonPath('error.code', 'documentation_folder_name_conflict');

        $updated = $this->patchJson('/api/v1/documentation/folders/'.$created['id'], [
            'expected_version' => 1,
            'name' => 'notes-v2',
            'idempotency_key' => 'folder-rename',
        ], $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame(2, $updated['version']);
        $this->patchJson('/api/v1/documentation/folders/'.$created['id'], [
            'expected_version' => 1,
            'name' => 'stale-name',
            'idempotency_key' => 'folder-stale-rename',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_folder_version_conflict');

        $document = $this->postJson('/api/v1/documentation', [
            'title' => 'Notes',
            'filename' => 'notes.md',
            'folder_path' => 'notes-v2',
            'content' => '# Notes',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $this->deleteJson('/api/v1/documentation/folders/'.$created['id'], [
            'expected_version' => 2,
            'idempotency_key' => 'folder-delete-not-empty',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_folder_not_empty');

        $this->deleteJson('/api/v1/documentation/'.$document['id'], [
            'expected_revision' => $document['revision'],
        ], $this->auth('alice-token'))->assertOk();
        $this->deleteJson('/api/v1/documentation/folders/'.$created['id'], [
            'expected_version' => 2,
            'idempotency_key' => 'folder-delete-final',
        ], $this->auth('alice-token'))->assertOk()->assertJsonPath('data.state', 'deleted');
        $this->deleteJson('/api/v1/documentation/folders/'.$created['id'], [
            'expected_version' => 2,
            'idempotency_key' => 'folder-delete-final',
        ], $this->auth('alice-token'))->assertOk()->assertJsonPath('data.state', 'deleted');

        $activity = $this->getJson('/api/v1/documentation/folders/'.$created['id'].'/activity', $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(3, 'data');
        $this->assertSame(['deleted', 'updated', 'created'], array_column($activity->json('data'), 'action'));
        $this->assertSame(3, DB::table('documentation_folder_audit_events')->where('folder_id', $created['id'])->count());
        $this->getJson('/api/v1/documentation/tree?parent_id='.$created['id'], $this->auth('alice-token'))->assertNotFound();
        $replacement = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'notes-v2',
            'idempotency_key' => 'folder-recreate-after-delete',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $this->assertNotSame($created['id'], $replacement['id']);
    }

    public function test_personal_and_organization_folder_scopes_are_enforced_server_side(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $this->signIn('member-token');
        $personal = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'private',
            'idempotency_key' => 'personal-folder',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $this->getJson('/api/v1/documentation/tree?parent_id='.$personal['id'], $this->auth('bob-token'))->assertNotFound();
        $this->getJson('/api/v1/documentation/tree', $this->auth('bob-token'))->assertOk()->assertJsonCount(0, 'data.folders');

        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology',
            'employee_id' => 'EMP-OWNER',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $organizationId = $organization['id'];
        $this->postJson('/api/v1/organizations/'.$organizationId.'/members', [
            'email' => 'member@example.com',
            'employee_id' => 'EMP-MEMBER',
            'role' => 'staff',
        ], $this->auth('alice-token'))->assertCreated();

        $shared = $this->postJson('/api/v1/documentation/folders', [
            'scope' => 'organization',
            'organization_id' => $organizationId,
            'name' => 'policies',
            'idempotency_key' => 'organization-folder',
        ], $this->auth('alice-token'))->assertCreated()->json('data');

        $this->getJson('/api/v1/documentation/tree?scope=organization&organization_id='.$organizationId, $this->auth('member-token'))
            ->assertOk()->assertJsonPath('data.folders.0.id', $shared['id']);
        $this->postJson('/api/v1/documentation/folders', [
            'scope' => 'organization',
            'organization_id' => $organizationId,
            'name' => 'staff-cannot-create',
            'idempotency_key' => 'staff-folder',
        ], $this->auth('member-token'))->assertForbidden();
        $this->getJson('/api/v1/documentation/tree?scope=organization&organization_id='.$organizationId, $this->auth('bob-token'))
            ->assertForbidden();
    }

    public function test_import_rejects_folder_path_case_collision_instead_of_creating_a_duplicate(): void
    {
        $this->signIn('alice-token');
        $this->postJson('/api/v1/documentation/folders', [
            'name' => 'Policies',
            'idempotency_key' => 'folder-case-policy',
        ], $this->auth('alice-token'))->assertCreated();

        $this->postJson('/api/v1/documentation', [
            'title' => 'Policy',
            'filename' => 'policy.md',
            'folder_path' => 'policies',
            'content' => '# Policy',
        ], $this->auth('alice-token'))->assertUnprocessable()
            ->assertJsonValidationErrors('folder_path');

        $this->assertSame(1, DB::table('documentation_folders')
            ->where('scope_owner_key', 'user:'.DB::table('users')->where('email', 'alice@example.com')->value('id'))
            ->count());
    }

    public function test_invalid_folder_names_and_paths_are_rejected(): void
    {
        $this->signIn('alice-token');
        foreach (['', '.', '..', '../escape', 'nested/name', "bad\nname"] as $index => $name) {
            $this->postJson('/api/v1/documentation/folders', [
                'name' => $name,
                'idempotency_key' => 'invalid-folder-'.$index,
            ], $this->auth('alice-token'))->assertUnprocessable();
        }
    }

    private function signIn(string $token): void
    {
        $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
