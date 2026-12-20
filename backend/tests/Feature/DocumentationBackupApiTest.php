<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class DocumentationBackupApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'alice-token' => ['sub' => 'google-alice', 'email' => 'alice@example.com', 'email_verified' => true, 'name' => 'Alice'],
            'bob-token' => ['sub' => 'google-bob', 'email' => 'bob@example.com', 'email_verified' => true, 'name' => 'Bob'],
        ]));
    }

    public function test_export_contains_encrypted_revisions_audit_and_a_verifiable_manifest(): void
    {
        $this->signIn('alice-token');
        $folder = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'policies',
            'idempotency_key' => 'backup-folder-create',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $document = $this->postJson('/api/v1/documentation', [
            'title' => 'Ward policy',
            'filename' => 'ward-policy.md',
            'folder_path' => 'policies',
            'content' => '# Private policy body',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $this->putJson('/api/v1/documentation/'.$document['id'], [
            'expected_revision' => $document['revision'],
            'content' => '# Updated private policy body',
            'idempotency_key' => 'backup-revision-update',
        ], $this->auth('alice-token'))->assertOk();

        $backup = $this->getJson('/api/v1/documentation/backup/export', $this->auth('alice-token'))
            ->assertOk()->json('data');
        $payload = $backup['payload'];
        $manifest = $backup['manifest'];

        $this->assertSame('phakphum.documentation.backup', $manifest['format']);
        $this->assertSame(1, $manifest['schema_version']);
        $this->assertSame('user:'.DB::table('users')->where('email', 'alice@example.com')->value('id'), $manifest['scope_owner_key']);
        $this->assertSame(1, $manifest['counts']['folders']);
        $this->assertSame(1, $manifest['counts']['documents']);
        $this->assertSame(2, $manifest['counts']['revisions']);
        $this->assertSame(2, $manifest['counts']['document_audit_events']);
        $this->assertSame(1, $manifest['counts']['folder_audit_events']);
        $this->assertSame($folder['id'], $payload['documents'][0]['folder_id']);
        $this->assertStringNotContainsString('# Private policy body', $payload['revisions'][0]['encrypted_content']);
        $this->assertSame(
            hash('sha256', $this->canonicalJson($payload)),
            $manifest['payload_sha256'],
        );
        $this->assertSame(strlen($this->canonicalJson($payload)), $manifest['payload_bytes']);
        $this->assertSame(hash_hmac('sha256', $this->canonicalJson($payload), (string) config('app.key')), $manifest['payload_hmac']);
    }

    public function test_restore_preview_reports_changes_without_writing_and_can_be_applied_after_confirmation(): void
    {
        $this->signIn('alice-token');
        $folder = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'preview',
            'idempotency_key' => 'preview-folder-create',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $document = $this->postJson('/api/v1/documentation', [
            'title' => 'Preview guide',
            'filename' => 'preview.md',
            'folder_path' => 'preview',
            'content' => '# Preview guide',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $backup = $this->getJson('/api/v1/documentation/backup/export', $this->auth('alice-token'))
            ->assertOk()->json('data');

        DB::table('documentation_audit_events')->delete();
        DB::table('documentation_folder_audit_events')->delete();
        DB::table('documentation_revisions')->delete();
        DB::table('documentation_documents')->delete();
        DB::table('documentation_folders')->delete();

        $preview = $this->postJson('/api/v1/documentation/backup/preview', [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'preview-run-1',
        ], $this->auth('alice-token'))->assertOk()->json('data');

        $this->assertSame('preview', $preview['status']);
        $this->assertSame(1, $preview['counts']['inserted']['folders']);
        $this->assertSame(1, $preview['counts']['inserted']['documents']);
        $this->assertSame(1, $preview['counts']['inserted']['revisions']);
        $this->assertSame(0, $preview['counts']['skipped']['folders']);
        $this->assertSame(0, $preview['counts']['skipped']['documents']);
        $this->assertSame(0, $preview['counts']['skipped']['revisions']);
        $this->assertDatabaseCount('documentation_folders', 0);
        $this->assertDatabaseCount('documentation_documents', 0);
        $this->assertDatabaseCount('documentation_revisions', 0);
        $this->assertDatabaseCount('documentation_audit_events', 0);
        $this->assertDatabaseCount('documentation_folder_audit_events', 0);
        $this->assertDatabaseCount('documentation_backup_restore_runs', 0);

        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'restore-after-preview',
        ], $this->auth('alice-token'))->assertOk()->assertJsonPath('data.status', 'restored');

        $this->assertDatabaseHas('documentation_folders', ['id' => $folder['id']]);
        $this->assertDatabaseHas('documentation_documents', ['id' => $document['id']]);
        $this->assertDatabaseCount('documentation_backup_restore_runs', 1);
    }

    public function test_restore_merges_missing_records_and_replays_idempotently_without_overwriting(): void
    {
        $this->signIn('alice-token');
        $folder = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'handbook',
            'idempotency_key' => 'restore-folder-create',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $document = $this->postJson('/api/v1/documentation', [
            'title' => 'Handbook',
            'filename' => 'handbook.md',
            'folder_path' => 'handbook',
            'content' => '# Handbook',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $backup = $this->getJson('/api/v1/documentation/backup/export', $this->auth('alice-token'))
            ->assertOk()->json('data');

        DB::table('documentation_audit_events')->delete();
        DB::table('documentation_folder_audit_events')->delete();
        DB::table('documentation_revisions')->delete();
        DB::table('documentation_documents')->delete();
        DB::table('documentation_folders')->delete();

        $payload = [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'restore-run-1',
        ];
        $this->postJson('/api/v1/documentation/backup/restore', $payload, $this->auth('alice-token'))
            ->assertOk()->assertJsonPath('data.status', 'restored')
            ->assertJsonPath('data.counts.inserted.folders', 1)
            ->assertJsonPath('data.counts.inserted.documents', 1)
            ->assertJsonPath('data.counts.inserted.revisions', 1);
        $this->assertDatabaseHas('documentation_folders', ['id' => $folder['id']]);
        $this->assertDatabaseHas('documentation_documents', ['id' => $document['id']]);
        $this->assertSame(1, DB::table('documentation_backup_restore_runs')->count());

        $this->postJson('/api/v1/documentation/backup/restore', $payload, $this->auth('alice-token'))
            ->assertOk()->assertJsonPath('data.status', 'replayed');
        $this->assertSame(1, DB::table('documentation_documents')->count());
        $this->assertSame(1, DB::table('documentation_backup_restore_runs')->count());
    }

    public function test_backup_round_trip_preserves_soft_deleted_folder_tombstones_and_documents(): void
    {
        $this->signIn('alice-token');
        $folder = $this->postJson('/api/v1/documentation/folders', [
            'name' => 'archive',
            'idempotency_key' => 'tombstone-folder-create',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $document = $this->postJson('/api/v1/documentation', [
            'title' => 'Archived note',
            'filename' => 'archived.md',
            'folder_path' => 'archive',
            'content' => '# Archived note',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        $this->deleteJson('/api/v1/documentation/'.$document['id'], [
            'expected_revision' => $document['revision'],
        ], $this->auth('alice-token'))->assertOk();
        $this->deleteJson('/api/v1/documentation/folders/'.$folder['id'], [
            'expected_version' => 1,
            'idempotency_key' => 'tombstone-folder-delete',
        ], $this->auth('alice-token'))->assertOk();

        $backup = $this->getJson('/api/v1/documentation/backup/export', $this->auth('alice-token'))
            ->assertOk()->json('data');
        DB::table('documentation_audit_events')->delete();
        DB::table('documentation_folder_audit_events')->delete();
        DB::table('documentation_revisions')->delete();
        DB::table('documentation_documents')->delete();
        DB::table('documentation_folders')->delete();

        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'restore-tombstone-run',
        ], $this->auth('alice-token'))->assertOk()->assertJsonPath('data.status', 'restored');

        $this->assertDatabaseHas('documentation_folders', [
            'id' => $folder['id'],
            'path' => '__deleted__/'.$folder['id'],
            'parent_key' => 'deleted',
        ]);
        $this->assertDatabaseHas('documentation_documents', [
            'id' => $document['id'],
            'folder_id' => $folder['id'],
            'folder_path' => 'archive',
        ]);
        $this->assertNotNull(DB::table('documentation_folders')->where('id', $folder['id'])->value('deleted_at'));
        $this->assertNotNull(DB::table('documentation_documents')->where('id', $document['id'])->value('deleted_at'));
    }

    public function test_restore_rejects_tampering_scope_mismatch_and_existing_data_conflicts_atomically(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $this->postJson('/api/v1/documentation', [
            'title' => 'Original',
            'filename' => 'original.md',
            'content' => '# Original',
        ], $this->auth('alice-token'))->assertCreated();
        $backup = $this->getJson('/api/v1/documentation/backup/export', $this->auth('alice-token'))
            ->assertOk()->json('data');

        $badCounts = $backup;
        $badCounts['manifest']['counts']['documents']++;
        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $badCounts['manifest'],
            'payload' => $badCounts['payload'],
            'idempotency_key' => 'backup-count-mismatch',
        ], $this->auth('alice-token'))->assertUnprocessable()
            ->assertJsonPath('error.code', 'documentation_backup_count_mismatch');

        $tampered = $backup;
        $tampered['payload']['documents'][0]['title'] = 'Tampered';
        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $tampered['manifest'],
            'payload' => $tampered['payload'],
            'idempotency_key' => 'tampered-backup',
        ], $this->auth('alice-token'))->assertUnprocessable()
            ->assertJsonPath('error.code', 'documentation_backup_checksum_mismatch');

        $forged = $backup;
        $forged['payload']['documents'][0]['title'] = 'Forged but rehashed';
        $forgedCanonical = $this->canonicalJson($forged['payload']);
        $forged['manifest']['payload_sha256'] = hash('sha256', $forgedCanonical);
        $forged['manifest']['payload_bytes'] = strlen($forgedCanonical);
        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $forged['manifest'],
            'payload' => $forged['payload'],
            'idempotency_key' => 'forged-backup',
        ], $this->auth('alice-token'))->assertUnprocessable()
            ->assertJsonPath('error.code', 'documentation_backup_authentication_failed');

        $wrongScope = $backup;
        $wrongScope['manifest']['scope_owner_key'] = 'user:999999';
        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $wrongScope['manifest'],
            'payload' => $wrongScope['payload'],
            'idempotency_key' => 'wrong-scope-backup',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_backup_scope_mismatch');

        $current = DB::table('documentation_documents')->first();
        $currentDetail = $this->getJson('/api/v1/documentation/'.$current->id, $this->auth('alice-token'))
            ->assertOk()->json('data');
        $updated = $this->putJson('/api/v1/documentation/'.$current->id, [
            'expected_revision' => $currentDetail['revision'],
            'content' => '# Changed after backup',
            'idempotency_key' => 'change-after-backup',
        ], $this->auth('alice-token'))->assertOk()->json('data');
        $this->postJson('/api/v1/documentation/backup/preview', [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'conflicting-preview',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_backup_restore_conflict');
        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'conflicting-backup',
        ], $this->auth('alice-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_backup_restore_conflict');
        $this->assertSame('Original', DB::table('documentation_documents')->value('title'));
        $afterConflict = $this->getJson('/api/v1/documentation/'.$current->id, $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertSame('# Changed after backup', $afterConflict['content']);
        $this->assertSame((int) $updated['revision'], (int) $afterConflict['revision']);

        $this->postJson('/api/v1/documentation/backup/restore', [
            'manifest' => $backup['manifest'],
            'payload' => $backup['payload'],
            'idempotency_key' => 'cross-user-restore',
        ], $this->auth('bob-token'))->assertConflict()
            ->assertJsonPath('error.code', 'documentation_backup_scope_mismatch');
        $this->assertSame(1, DB::table('documentation_documents')->count());
    }

    private function canonicalJson(mixed $value): string
    {
        return json_encode($this->canonicalize($value), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    }

    private function canonicalize(mixed $value): mixed
    {
        if (! is_array($value)) {
            return $value;
        }
        if (array_is_list($value)) {
            return array_map(fn ($item): mixed => $this->canonicalize($item), $value);
        }
        ksort($value, SORT_STRING);
        foreach ($value as $key => $item) {
            $value[$key] = $this->canonicalize($item);
        }

        return $value;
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
