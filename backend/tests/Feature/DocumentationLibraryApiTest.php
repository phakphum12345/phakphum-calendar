<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class DocumentationLibraryApiTest extends TestCase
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

    public function test_personal_markdown_is_encrypted_revisioned_and_private_to_its_owner(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $created = $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))
            ->assertCreated()->json('data');

        $this->assertSame('v1:'.hash('sha256', "# Private\n\nAlice only."), $created['revision']);
        $stored = DB::table('documentation_revisions')->where('id', $created['revision_id'])->first();
        $this->assertStringNotContainsString('Alice only', $stored->encrypted_content);
        $this->getJson('/api/v1/documentation/'.$created['id'], $this->auth('alice-token'))
            ->assertOk()->assertJsonPath('data.content', "# Private\n\nAlice only.");
        $this->getJson('/api/v1/documentation/'.$created['id'], $this->auth('bob-token'))->assertNotFound();
        $this->getJson('/api/v1/documentation', $this->auth('bob-token'))->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_update_uses_compare_and_set_and_restore_appends_a_new_immutable_revision(): void
    {
        $this->signIn('alice-token');
        $created = $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))
            ->assertCreated()->json('data');
        $updated = $this->putJson('/api/v1/documentation/'.$created['id'], [
            'expected_revision' => $created['revision'],
            'content' => "# Revised\n\nSecond version.",
            'idempotency_key' => 'doc-update-1',
            'change_note' => 'Update content',
        ], $this->auth('alice-token'))->assertOk()->json('data');

        $this->assertSame(2, $updated['revision_number']);
        $this->putJson('/api/v1/documentation/'.$created['id'], [
            'expected_revision' => $created['revision'],
            'content' => 'Stale write',
            'idempotency_key' => 'doc-update-stale',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_revision_conflict');

        $history = $this->getJson('/api/v1/documentation/'.$created['id'].'/revisions', $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(2, 'data')->json('data');
        $restored = $this->postJson('/api/v1/documentation/'.$created['id'].'/restore', [
            'expected_revision' => $updated['revision'],
            'target_revision_id' => $created['revision_id'],
            'idempotency_key' => 'doc-restore-1',
        ], $this->auth('alice-token'))->assertOk()->json('data');

        $this->assertSame(3, $restored['revision_number']);
        $this->assertSame("# Private\n\nAlice only.", $restored['content']);
        $replayedRestore = $this->postJson('/api/v1/documentation/'.$created['id'].'/restore', [
            'expected_revision' => $updated['revision'],
            'target_revision_id' => $created['revision_id'],
            'idempotency_key' => 'doc-restore-1',
        ], $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame($restored['revision'], $replayedRestore['revision']);
        $this->assertSame(2, count($history), 'Restore must not mutate or delete prior revisions.');
        $this->assertSame(3, DB::table('documentation_revisions')->where('document_id', $created['id'])->count());
    }

    public function test_same_filename_is_a_conflict_and_invalid_markdown_inputs_are_rejected(): void
    {
        $this->signIn('alice-token');
        $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))->assertCreated();
        $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))
            ->assertConflict()->assertJsonPath('error.code', 'document_name_conflict');
        $this->postJson('/api/v1/documentation', $this->payload(['filename' => '../secret.md']), $this->auth('alice-token'))
            ->assertUnprocessable();
        $this->postJson('/api/v1/documentation', $this->payload(['folder_path' => '../outside']), $this->auth('alice-token'))
            ->assertUnprocessable();
        $this->postJson('/api/v1/documentation', $this->payload(['content' => " \n\t "]), $this->auth('alice-token'))
            ->assertUnprocessable();
    }

    public function test_organization_documents_are_readable_by_active_members_but_only_owner_and_admin_can_write(): void
    {
        $this->signIn('alice-token');
        $this->signIn('member-token');
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'EMP-OWNER',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $organizationId = $organization['id'];
        $this->postJson('/api/v1/organizations/'.$organizationId.'/members', [
            'email' => 'member@example.com', 'employee_id' => 'EMP-MEMBER', 'role' => 'staff',
        ], $this->auth('alice-token'))->assertCreated();

        $payload = $this->payload([
            'scope' => 'organization', 'organization_id' => $organizationId,
            'filename' => 'shared.md', 'title' => 'Shared',
        ]);
        $document = $this->postJson('/api/v1/documentation', $payload, $this->auth('alice-token'))
            ->assertCreated()->json('data');
        $this->getJson('/api/v1/documentation?scope=organization&organization_id='.$organizationId, $this->auth('member-token'))
            ->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/v1/documentation/'.$document['id'], $this->auth('member-token'))->assertOk();
        $this->putJson('/api/v1/documentation/'.$document['id'], [
            'expected_revision' => $document['revision'], 'content' => 'Member edit',
            'idempotency_key' => 'member-edit',
        ], $this->auth('member-token'))->assertForbidden();
    }

    public function test_soft_deleted_document_is_not_listed_or_readable(): void
    {
        $this->signIn('alice-token');
        $document = $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))
            ->assertCreated()->json('data');
        $this->deleteJson('/api/v1/documentation/'.$document['id'], [
            'expected_revision' => $document['revision'],
        ], $this->auth('alice-token'))->assertOk()->assertJsonPath('data.state', 'deleted');
        $this->getJson('/api/v1/documentation/'.$document['id'], $this->auth('alice-token'))->assertNotFound();
        $this->getJson('/api/v1/documentation', $this->auth('alice-token'))->assertOk()->assertJsonCount(0, 'data');
        $replacement = $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))
            ->assertCreated()->json('data');
        $this->assertNotSame($document['id'], $replacement['id']);
    }

    public function test_document_activity_is_scoped_and_records_mutations_without_markdown_bodies(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $created = $this->postJson('/api/v1/documentation', $this->payload(), $this->auth('alice-token'))
            ->assertCreated()->json('data');

        $updated = $this->putJson('/api/v1/documentation/'.$created['id'], [
            'expected_revision' => $created['revision'],
            'content' => "# Private\n\nChanged body must not enter audit metadata.",
            'idempotency_key' => 'audit-update-1',
        ], $this->auth('alice-token'))->assertOk()->json('data');

        $activity = $this->getJson('/api/v1/documentation/'.$created['id'].'/activity', $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(2, 'data');
        $this->assertSame(['updated', 'created'], array_column($activity->json('data'), 'action'));
        $this->assertStringNotContainsString('Changed body must not enter audit metadata', $activity->getContent());
        $this->getJson('/api/v1/documentation/'.$created['id'].'/activity', $this->auth('bob-token'))->assertNotFound();

        $this->deleteJson('/api/v1/documentation/'.$created['id'], [
            'expected_revision' => $updated['revision'],
        ], $this->auth('alice-token'))->assertOk();
        $this->assertSame(3, DB::table('documentation_audit_events')->where('document_id', $created['id'])->count());
        $this->assertSame('deleted', DB::table('documentation_audit_events')
            ->where('document_id', $created['id'])->where('action', 'deleted')->value('action'));
        $this->getJson('/api/v1/documentation/'.$created['id'].'/activity', $this->auth('alice-token'))
            ->assertOk()->assertJsonPath('data.0.action', 'deleted');
    }

    private function payload(array $overrides = []): array
    {
        return array_replace([
            'scope' => 'personal',
            'title' => 'Private notes',
            'filename' => 'notes.md',
            'folder_path' => 'clinical/rosters',
            'content' => "# Private\n\nAlice only.",
        ], $overrides);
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
