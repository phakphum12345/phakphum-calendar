<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class DocumentationBackupController extends Controller
{
    private const MAX_BACKUP_BYTES = 5242880;

    private const ROW_LIMITS = [
        'folders' => 5000,
        'documents' => 2000,
        'revisions' => 10000,
        'document_audit_events' => 20000,
        'folder_audit_events' => 20000,
    ];

    private const COLUMNS = [
        'folders' => [
            'id', 'scope', 'owner_user_id', 'organization_id', 'scope_owner_key', 'parent_id',
            'parent_key', 'name', 'name_key', 'path', 'version', 'created_by', 'updated_by',
            'deleted_at', 'created_at', 'updated_at',
        ],
        'documents' => [
            'id', 'scope', 'owner_user_id', 'organization_id', 'scope_owner_key', 'folder_path',
            'folder_id', 'title', 'filename', 'filename_key', 'current_revision_id',
            'current_revision_number', 'deleted_at', 'created_at', 'updated_at',
        ],
        'revisions' => [
            'id', 'document_id', 'revision_number', 'content_sha256', 'encrypted_content',
            'author_user_id', 'change_note', 'idempotency_key', 'created_at', 'updated_at',
        ],
        'document_audit_events' => [
            'id', 'scope', 'scope_owner_key', 'actor_user_id', 'document_id', 'revision_id',
            'action', 'request_id', 'metadata', 'created_at',
        ],
        'folder_audit_events' => [
            'id', 'scope', 'scope_owner_key', 'actor_user_id', 'folder_id', 'action',
            'idempotency_key', 'request_sha256', 'request_id', 'metadata', 'created_at',
        ],
    ];

    public function export(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'scope' => ['sometimes', 'in:personal,organization'],
            'organization_id' => ['required_if:scope,organization', 'nullable', 'uuid'],
        ]);
        $scope = $this->scope(
            $request,
            false,
            $validated['scope'] ?? 'personal',
            $validated['organization_id'] ?? null,
        );

        $folderQuery = DB::table('documentation_folders')->where('scope_owner_key', $scope['key']);
        $documentQuery = DB::table('documentation_documents')->where('scope_owner_key', $scope['key']);
        $folderCount = $folderQuery->count();
        $documentCount = $documentQuery->count();
        if ($folderCount > self::ROW_LIMITS['folders']) {

            return $this->tooLarge($folderCount, self::ROW_LIMITS['folders']);
        }
        if ($documentCount > self::ROW_LIMITS['documents']) {

            return $this->tooLarge($documentCount, self::ROW_LIMITS['documents']);
        }
        $documentIds = $documentQuery->pluck('id')->all();
        $revisionQuery = DB::table('documentation_revisions')->whereIn('document_id', $documentIds);
        $documentAuditQuery = DB::table('documentation_audit_events')->where('scope_owner_key', $scope['key']);
        $folderAuditQuery = DB::table('documentation_folder_audit_events')->where('scope_owner_key', $scope['key']);
        foreach ([
            'revisions' => $revisionQuery,
            'document_audit_events' => $documentAuditQuery,
            'folder_audit_events' => $folderAuditQuery,
        ] as $collection => $query) {
            $count = $query->count();
            if ($count > self::ROW_LIMITS[$collection]) {

                return $this->tooLarge($count, self::ROW_LIMITS[$collection]);
            }
        }

        $folders = $folderQuery->orderBy('path')->get()->map(fn (object $row): array => (array) $row)->all();
        $documents = $documentQuery->orderBy('id')->get()->map(fn (object $row): array => (array) $row)->all();
        $revisions = $revisionQuery->orderBy('document_id')->orderBy('revision_number')
            ->get()->map(fn (object $row): array => (array) $row)->all();
        $documentAudit = $documentAuditQuery->orderBy('id')->get()->map(fn (object $row): array => (array) $row)->all();
        $folderAudit = $folderAuditQuery->orderBy('id')->get()->map(fn (object $row): array => (array) $row)->all();

        $payload = [
            'folders' => $folders,
            'documents' => $documents,
            'revisions' => $revisions,
            'document_audit_events' => $documentAudit,
            'folder_audit_events' => $folderAudit,
        ];
        foreach (self::ROW_LIMITS as $key => $limit) {
            if (count($payload[$key]) > $limit) {

                return $this->tooLarge(count($payload[$key]), $limit);
            }
        }
        foreach (self::ROW_LIMITS as $collection => $limit) {
            foreach ($payload[$collection] as $row) {
                if (is_array($row) === false) {

                    return $this->invalid('documentation_backup_payload_invalid', 'Every backup collection entry must be a record object.', ['collection' => $collection]);
                }
            }
        }
        $canonical = $this->canonicalJson($payload);
        $payloadBytes = strlen($canonical);
        if ($payloadBytes > self::MAX_BACKUP_BYTES) {

            return $this->tooLarge($payloadBytes, self::MAX_BACKUP_BYTES);
        }

        return response()->json([
            'data' => [
                'manifest' => [
                    'format' => 'phakphum.documentation.backup',
                    'schema_version' => 1,
                    'scope' => $scope['scope'],
                    'organization_id' => $scope['organization_id'],
                    'scope_owner_key' => $scope['key'],
                    'created_at' => now()->toIso8601String(),
                    'key_fingerprint' => hash('sha256', (string) config('app.key')),
                    'payload_sha256' => hash('sha256', $canonical),
                    'payload_hmac' => hash_hmac('sha256', $canonical, (string) config('app.key')),
                    'payload_bytes' => $payloadBytes,
                    'counts' => array_map('count', $payload),
                ],
                'payload' => $payload,
            ],
        ]);
    }

    public function preview(Request $request): JsonResponse
    {
        $request->merge(['preview' => true]);

        return $this->restore($request);
    }

    public function restore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'manifest' => ['required', 'array'],
            'payload' => ['required', 'array'],
            'idempotency_key' => ['required', 'string', 'min:1', 'max:128'],
            'preview' => ['sometimes', 'boolean'],
        ]);
        $manifest = $validated['manifest'];
        $payload = $validated['payload'];
        $preview = (bool) ($validated['preview'] ?? false);
        if (($manifest['format'] ?? null) !== 'phakphum.documentation.backup'
            || (int) ($manifest['schema_version'] ?? 0) !== 1) {

            return $this->invalid('documentation_backup_format_invalid', 'Unsupported documentation backup format or schema version.');
        }
        if (is_string($manifest['payload_sha256'] ?? null) === false
            || preg_match('/^[a-f0-9]{64}$/', $manifest['payload_sha256']) !== 1
            || is_string($manifest['payload_hmac'] ?? null) === false
            || preg_match('/^[a-f0-9]{64}$/', $manifest['payload_hmac']) !== 1) {

            return $this->invalid('documentation_backup_checksum_missing', 'The backup payload checksum or authentication code is missing or invalid.');
        }
        if (hash_equals(hash('sha256', (string) config('app.key')), (string) ($manifest['key_fingerprint'] ?? '')) === false) {

            return $this->conflict('documentation_backup_key_mismatch', 'This backup was encrypted with a different application key.');
        }

        $scope = $this->scope(
            $request,
            true,
            (string) ($manifest['scope'] ?? 'personal'),
            isset($manifest['organization_id']) ? (string) $manifest['organization_id'] : null,
        );
        if (is_string($manifest['scope_owner_key'] ?? null) === false
            || hash_equals($scope['key'], $manifest['scope_owner_key']) === false) {

            return $this->conflict('documentation_backup_scope_mismatch', 'The backup belongs to a different personal or organization scope.');
        }

        foreach (self::ROW_LIMITS as $key => $limit) {
            if (isset($payload[$key]) === false || is_array($payload[$key]) === false || array_is_list($payload[$key]) === false && $payload[$key] !== [] || count($payload[$key]) > $limit) {

                return $this->invalid('documentation_backup_payload_invalid', 'The backup payload is missing a collection or exceeds a safe record limit.', ['collection' => $key]);
            }
        }
        if (is_array($manifest['counts'] ?? null) === false) {

            return $this->invalid('documentation_backup_count_mismatch', 'The backup manifest is missing its record counts.', ['collection' => 'counts']);
        }
        foreach (self::ROW_LIMITS as $key => $limit) {
            $declaredCount = $manifest['counts'][$key] ?? null;
            if (is_int($declaredCount) === false || $declaredCount < 0 || $declaredCount !== count($payload[$key])) {

                return $this->invalid('documentation_backup_count_mismatch', 'The manifest record counts do not match the payload.', ['collection' => $key]);
            }
        }
        $canonical = $this->canonicalJson($payload);
        $payloadBytes = strlen($canonical);
        if ($payloadBytes > self::MAX_BACKUP_BYTES) {

            return $this->tooLarge($payloadBytes, self::MAX_BACKUP_BYTES);
        }
        $payloadHash = hash('sha256', $canonical);
        if (hash_equals($manifest['payload_sha256'], $payloadHash) === false) {

            return $this->invalid('documentation_backup_checksum_mismatch', 'The backup payload checksum does not match its manifest.');
        }
        $expectedHmac = hash_hmac('sha256', $canonical, (string) config('app.key'));
        if (hash_equals($manifest['payload_hmac'], $expectedHmac) === false) {

            return $this->invalid('documentation_backup_authentication_failed', 'The backup authentication code does not match. The file may have been modified.');
        }
        if (isset($manifest['payload_bytes']) && (int) $manifest['payload_bytes'] !== $payloadBytes) {

            return $this->invalid('documentation_backup_size_mismatch', 'The backup payload size does not match its manifest.');
        }

        $result = DB::transaction(function () use ($request, $scope, $validated, $payload, $payloadHash, $preview): array {
            $this->lockScope($scope);
            $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            if ($preview === false) {
                $existingRun = DB::table('documentation_backup_restore_runs')
                    ->where('scope_owner_key', $scope['key'])
                    ->where('idempotency_key', $validated['idempotency_key'])
                    ->first();
                if ($existingRun !== null) {
                    if (hash_equals($existingRun->payload_sha256, $payloadHash) === false) {

                        return ['status' => 'idempotency_conflict'];
                    }

                    return [
                        'status' => 'replayed',
                        'counts' => json_decode($existingRun->imported_counts, true) ?: [],
                    ];
                }
            }

            $conflicts = $this->findRestoreConflicts($scope, $payload);
            if ($conflicts !== []) {

                return ['status' => 'conflict', 'conflicts' => array_slice($conflicts, 0, 50)];
            }

            if ($preview) {
                $planned = [];
                $skipped = [];
                foreach (self::COLUMNS as $collection => $columns) {
                    $table = match ($collection) {
                        'folders' => 'documentation_folders',
                        'documents' => 'documentation_documents',
                        'revisions' => 'documentation_revisions',
                        'document_audit_events' => 'documentation_audit_events',
                        'folder_audit_events' => 'documentation_folder_audit_events',
                    };
                    $missing = $this->missingRows($table, 'id', $payload[$collection], $columns);
                    $planned[$collection] = count($missing);
                    $skipped[$collection] = count($payload[$collection]) - count($missing);
                }

                return [
                    'status' => 'preview',
                    'counts' => ['inserted' => $planned, 'skipped' => $skipped],
                ];
            }

            $inserted = [];
            $skipped = [];
            foreach (self::COLUMNS as $collection => $columns) {
                $inserted[$collection] = 0;
                $skipped[$collection] = 0;
            }

            $folders = $this->missingRows('documentation_folders', 'id', $payload['folders'], self::COLUMNS['folders']);
            $folderMap = [];
            foreach ($payload['folders'] as $folderRow) {
                $folderMap[$folderRow['id']] = $folderRow;
            }
            $depth = function (array $row) use ($folderMap): int {
                $depth = 0;
                $parentId = $row['parent_id'] ?? null;
                $visited = [];
                while ($parentId !== null && isset($folderMap[$parentId]) && isset($visited[$parentId]) === false) {
                    $visited[$parentId] = true;
                    $depth++;
                    $parentId = $folderMap[$parentId]['parent_id'] ?? null;
                }

                return $depth;
            };
            usort($folders, fn (array $left, array $right): int => $depth($left) <=> $depth($right));
            $this->insertRows('documentation_folders', $folders);
            $inserted['folders'] = count($folders);
            $skipped['folders'] = count($payload['folders']) - count($folders);

            foreach ([
                'documents' => 'documentation_documents',
                'revisions' => 'documentation_revisions',
                'document_audit_events' => 'documentation_audit_events',
                'folder_audit_events' => 'documentation_folder_audit_events',
            ] as $collection => $table) {
                $key = 'id';
                $rows = $this->missingRows($table, $key, $payload[$collection], self::COLUMNS[$collection]);
                $this->insertRows($table, $rows);
                $inserted[$collection] = count($rows);
                $skipped[$collection] = count($payload[$collection]) - count($rows);
            }

            DB::table('documentation_backup_restore_runs')->insert([
                'scope_owner_key' => $scope['key'],
                'actor_user_id' => $request->user()->id,
                'idempotency_key' => $validated['idempotency_key'],
                'payload_sha256' => $payloadHash,
                'imported_counts' => json_encode(['inserted' => $inserted, 'skipped' => $skipped], JSON_THROW_ON_ERROR),
                'created_at' => now(),
            ]);

            return ['status' => 'restored', 'counts' => ['inserted' => $inserted, 'skipped' => $skipped]];
        });

        if ($result['status'] === 'idempotency_conflict') {

            return $this->conflict('idempotency_key_conflict', 'This restore idempotency key was already used for a different backup.');
        }
        if ($result['status'] === 'conflict') {

            return $this->conflict('documentation_backup_restore_conflict', 'Restore would overwrite or collide with existing data. No records were changed.', $result['conflicts']);
        }

        return response()->json([
            'data' => [
                'status' => $result['status'],
                'payload_sha256' => $payloadHash,
                'counts' => $result['counts'],
            ],
        ]);
    }

    private function findRestoreConflicts(array $scope, array $payload): array
    {
        $conflicts = [];
        foreach (self::ROW_LIMITS as $collection => $limit) {
            $seenIds = [];
            foreach ($payload[$collection] as $row) {
                if (is_array($row) === false || array_key_exists('id', $row) === false) {
                    $conflicts[] = ['collection' => $collection, 'reason' => 'invalid_row_shape'];

                    continue;
                }
                $id = (string) $row['id'];
                if (isset($seenIds[$id])) {
                    $conflicts[] = ['collection' => $collection, 'id' => $id, 'reason' => 'duplicate_id_in_payload'];
                }
                $seenIds[$id] = true;
            }
        }
        $seenFolderPaths = [];
        foreach ($payload['folders'] as $row) {
            if (is_array($row) && isset($row['path'])) {
                if (isset($seenFolderPaths[$row['path']])) {
                    $conflicts[] = ['collection' => 'folders', 'path' => $row['path'], 'reason' => 'duplicate_path_in_payload'];
                }
                $seenFolderPaths[$row['path']] = true;
            }
        }
        $seenDocumentLocations = [];
        foreach ($payload['documents'] as $row) {
            if (is_array($row) && isset($row['filename_key'])) {
                $key = json_encode([$row['folder_path'] ?? '', $row['filename_key']], JSON_THROW_ON_ERROR);
                if (isset($seenDocumentLocations[$key])) {
                    $conflicts[] = ['collection' => 'documents', 'id' => $row['id'] ?? null, 'reason' => 'duplicate_location_in_payload'];
                }
                $seenDocumentLocations[$key] = true;
            }
        }
        $seenRevisionKeys = [];
        foreach ($payload['revisions'] as $row) {
            if (is_array($row) && isset($row['document_id'], $row['revision_number'])) {
                $key = json_encode([$row['document_id'], $row['revision_number']], JSON_THROW_ON_ERROR);
                if (isset($seenRevisionKeys[$key])) {
                    $conflicts[] = ['collection' => 'revisions', 'id' => $row['id'] ?? null, 'reason' => 'duplicate_revision_number_in_payload'];
                }
                $seenRevisionKeys[$key] = true;
            }
        }
        $folderRows = [];
        foreach ($payload['folders'] as $row) {
            if (is_array($row) && isset($row['id'])) {
                $folderRows[$row['id']] = $row;
            }
        }
        $documentRows = [];
        foreach ($payload['documents'] as $row) {
            if (is_array($row) && isset($row['id'])) {
                $documentRows[$row['id']] = $row;
            }
        }
        $revisionRows = [];
        foreach ($payload['revisions'] as $row) {
            if (is_array($row) && isset($row['id'])) {
                $revisionRows[$row['id']] = $row;
            }
        }
        $folderIds = array_fill_keys(array_keys($folderRows), true);
        $documentIds = array_fill_keys(array_keys($documentRows), true);
        $revisionIds = array_fill_keys(array_keys($revisionRows), true);

        foreach ($payload['folders'] as $row) {
            if ($this->validUuid($row['id'] ?? null) === false
                || $this->rowShapeIsValid('folders', $row) === false
                || $this->scopeRowMatches($row, $scope) === false) {
                $conflicts[] = ['collection' => 'folders', 'id' => $row['id'] ?? null, 'reason' => 'invalid_identity_scope_or_shape'];

                continue;
            }
            if (($row['created_by'] ?? null) !== null && DB::table('users')->where('id', $row['created_by'])->exists() === false
                || ($row['updated_by'] ?? null) !== null && DB::table('users')->where('id', $row['updated_by'])->exists() === false) {
                $conflicts[] = ['collection' => 'folders', 'id' => $row['id'], 'reason' => 'unknown_actor'];
            }
            $parentId = $row['parent_id'] ?? null;
            $parentPath = null;
            if ($parentId !== null) {
                $parentPath = $folderRows[$parentId]['path'] ?? DB::table('documentation_folders')
                    ->where('id', $parentId)->where('scope_owner_key', $scope['key'])->value('path');
                if (is_string($parentPath) === false) {
                    $conflicts[] = ['collection' => 'folders', 'id' => $row['id'], 'reason' => 'missing_parent'];
                }
            }
            if (($row['deleted_at'] ?? null) !== null) {
                if (($row['parent_key'] ?? null) !== 'deleted'
                    || ($row['path'] ?? null) !== '__deleted__/'.$row['id']
                    || ($row['name_key'] ?? null) !== null) {
                    $conflicts[] = ['collection' => 'folders', 'id' => $row['id'], 'reason' => 'invalid_deleted_folder_tombstone'];
                }
            } else {
                $parentKey = $parentId ?? 'root';
                $expectedPath = $parentPath === null ? $row['name'] : $parentPath.'/'.$row['name'];
                if (($row['parent_key'] ?? null) !== $parentKey || ($row['path'] ?? null) !== $expectedPath) {
                    $conflicts[] = ['collection' => 'folders', 'id' => $row['id'], 'reason' => 'invalid_parent_path'];
                }
            }
            $existingPath = DB::table('documentation_folders')->where('scope_owner_key', $scope['key'])
                ->where('path', $row['path'] ?? '')->where('id', '<>', $row['id'])->exists();
            if ($existingPath) {
                $conflicts[] = ['collection' => 'folders', 'id' => $row['id'], 'reason' => 'path_collision'];
            }
            if ($this->rowDiffers('documentation_folders', $row, self::COLUMNS['folders'])) {
                $conflicts[] = ['collection' => 'folders', 'id' => $row['id'], 'reason' => 'id_collision'];
            }
        }

        foreach ($payload['documents'] as $row) {
            if ($this->validUuid($row['id'] ?? null) === false
                || $this->rowShapeIsValid('documents', $row) === false
                || $this->scopeRowMatches($row, $scope) === false) {
                $conflicts[] = ['collection' => 'documents', 'id' => $row['id'] ?? null, 'reason' => 'invalid_identity_scope_or_shape'];

                continue;
            }
            if (($row['folder_id'] ?? null) !== null
                && isset($folderIds[$row['folder_id']]) === false
                && DB::table('documentation_folders')->where('id', $row['folder_id'])->where('scope_owner_key', $scope['key'])->exists() === false) {
                $conflicts[] = ['collection' => 'documents', 'id' => $row['id'], 'reason' => 'missing_folder'];
            }
            $folderRecord = ($row['folder_id'] ?? null) === null
                ? null
                : ($folderRows[$row['folder_id']] ?? DB::table('documentation_folders')->where('id', $row['folder_id'])->first());
            $folderDeletedAt = $folderRecord === null ? null : data_get($folderRecord, 'deleted_at');
            $folderPathValue = $folderRecord === null ? null : data_get($folderRecord, 'path');
            if ((($row['folder_id'] ?? null) === null && ($row['folder_path'] ?? '') !== '')
                || ($folderRecord !== null && $folderDeletedAt === null && $folderPathValue !== ($row['folder_path'] ?? null))
                || ($folderRecord !== null && $folderDeletedAt !== null && ($row['deleted_at'] ?? null) === null)) {
                $conflicts[] = ['collection' => 'documents', 'id' => $row['id'], 'reason' => 'folder_path_mismatch'];
            }
            $currentRevisionId = $row['current_revision_id'] ?? null;
            if ($currentRevisionId === null && (int) ($row['current_revision_number'] ?? 0) !== 0) {
                $conflicts[] = ['collection' => 'documents', 'id' => $row['id'], 'reason' => 'current_revision_missing'];
            }
            if ($currentRevisionId !== null) {
                $currentRevision = $revisionRows[$currentRevisionId] ?? DB::table('documentation_revisions')->where('id', $currentRevisionId)->first();
                $revisionDocumentId = is_array($currentRevision) ? ($currentRevision['document_id'] ?? null) : ($currentRevision->document_id ?? null);
                $revisionNumber = is_array($currentRevision) ? (int) ($currentRevision['revision_number'] ?? 0) : (int) ($currentRevision->revision_number ?? 0);
                if ($currentRevision === null || $revisionDocumentId !== $row['id']
                    || $revisionNumber !== (int) $row['current_revision_number']) {
                    $conflicts[] = ['collection' => 'documents', 'id' => $row['id'], 'reason' => 'current_revision_mismatch'];
                }
            }
            if (($row['filename_key'] ?? null) !== null
                && DB::table('documentation_documents')->where('scope_owner_key', $scope['key'])
                    ->where('folder_path', $row['folder_path'])->where('filename_key', $row['filename_key'])
                    ->where('id', '<>', $row['id'])->exists()) {
                $conflicts[] = ['collection' => 'documents', 'id' => $row['id'], 'reason' => 'filename_collision'];
            }
            if ($this->rowDiffers('documentation_documents', $row, self::COLUMNS['documents'])) {
                $conflicts[] = ['collection' => 'documents', 'id' => $row['id'], 'reason' => 'id_collision'];
            }
        }

        foreach ($payload['revisions'] as $row) {
            if ($this->validUuid($row['id'] ?? null) === false
                || $this->rowShapeIsValid('revisions', $row) === false
                || (isset($documentIds[$row['document_id'] ?? '']) === false
                    && DB::table('documentation_documents')->where('id', $row['document_id'] ?? null)->where('scope_owner_key', $scope['key'])->exists() === false)
                || DB::table('users')->where('id', $row['author_user_id'] ?? null)->exists() === false) {
                $conflicts[] = ['collection' => 'revisions', 'id' => $row['id'] ?? null, 'reason' => 'invalid_reference'];

                continue;
            }

            try {
                $content = Crypt::decryptString((string) ($row['encrypted_content'] ?? ''));
            } catch (\Throwable) {
                $conflicts[] = ['collection' => 'revisions', 'id' => $row['id'], 'reason' => 'encryption_key_or_ciphertext_mismatch'];

                continue;
            }
            if (preg_match('/^[a-f0-9]{64}$/', (string) ($row['content_sha256'] ?? '')) !== 1
                || (int) ($row['revision_number'] ?? 0) < 1
                || hash_equals((string) ($row['content_sha256'] ?? ''), hash('sha256', $content)) === false) {
                $conflicts[] = ['collection' => 'revisions', 'id' => $row['id'], 'reason' => 'content_checksum_mismatch'];
            }
            if (DB::table('documentation_revisions')->where('document_id', $row['document_id'])
                ->where('revision_number', $row['revision_number'])->where('id', '<>', $row['id'])->exists()
                || ($row['idempotency_key'] ?? null) !== null && DB::table('documentation_revisions')
                    ->where('document_id', $row['document_id'])->where('idempotency_key', $row['idempotency_key'])
                    ->where('id', '<>', $row['id'])->exists()) {
                $conflicts[] = ['collection' => 'revisions', 'id' => $row['id'], 'reason' => 'revision_unique_collision'];
            }
            if ($this->rowDiffers('documentation_revisions', $row, self::COLUMNS['revisions'])) {
                $conflicts[] = ['collection' => 'revisions', 'id' => $row['id'], 'reason' => 'id_collision'];
            }
        }

        foreach ($payload['document_audit_events'] as $row) {
            if ($this->rowShapeIsValid('document_audit_events', $row) === false
                || is_numeric($row['id'] ?? null) === false || (int) $row['id'] < 1
                || DB::table('users')->where('id', $row['actor_user_id'] ?? null)->exists() === false
                || (isset($documentIds[$row['document_id'] ?? '']) === false
                    && DB::table('documentation_documents')->where('id', $row['document_id'] ?? null)->where('scope_owner_key', $scope['key'])->exists() === false)
                || ($row['scope_owner_key'] ?? null) !== $scope['key']
                || ($row['scope'] ?? null) !== $scope['scope']) {
                $conflicts[] = ['collection' => 'document_audit_events', 'id' => $row['id'] ?? null, 'reason' => 'invalid_reference_or_scope'];

                continue;
            }
            $revisionId = $row['revision_id'] ?? null;
            if ($revisionId !== null) {
                $revision = $revisionRows[$revisionId] ?? DB::table('documentation_revisions')->where('id', $revisionId)->first();
                $revisionDocumentId = is_array($revision) ? ($revision['document_id'] ?? null) : ($revision->document_id ?? null);
                if ($revision === null || $revisionDocumentId !== $row['document_id']) {
                    $conflicts[] = ['collection' => 'document_audit_events', 'id' => $row['id'], 'reason' => 'invalid_revision_reference'];
                }
            }
            if ($this->rowDiffers('documentation_audit_events', $row, self::COLUMNS['document_audit_events'])) {
                $conflicts[] = ['collection' => 'document_audit_events', 'id' => $row['id'], 'reason' => 'id_collision'];
            }
        }

        $seenFolderAuditKeys = [];
        foreach ($payload['folder_audit_events'] as $row) {
            if (is_array($row) && isset($row['idempotency_key'])) {
                if (isset($seenFolderAuditKeys[$row['idempotency_key']])) {
                    $conflicts[] = ['collection' => 'folder_audit_events', 'id' => $row['id'] ?? null, 'reason' => 'duplicate_idempotency_key_in_payload'];
                }
                $seenFolderAuditKeys[$row['idempotency_key']] = true;
            }
            if ($this->rowShapeIsValid('folder_audit_events', $row) === false
                || is_numeric($row['id'] ?? null) === false || (int) $row['id'] < 1
                || DB::table('users')->where('id', $row['actor_user_id'] ?? null)->exists() === false
                || (isset($folderIds[$row['folder_id'] ?? '']) === false
                    && DB::table('documentation_folders')->where('id', $row['folder_id'] ?? null)->where('scope_owner_key', $scope['key'])->exists() === false)
                || ($row['scope_owner_key'] ?? null) !== $scope['key'] || ($row['scope'] ?? null) !== $scope['scope']) {
                $conflicts[] = ['collection' => 'folder_audit_events', 'id' => $row['id'] ?? null, 'reason' => 'invalid_reference_or_scope'];

                continue;
            }
            if (DB::table('documentation_folder_audit_events')->where('scope_owner_key', $scope['key'])
                ->where('idempotency_key', $row['idempotency_key'])->where('id', '<>', $row['id'])->exists()) {
                $conflicts[] = ['collection' => 'folder_audit_events', 'id' => $row['id'], 'reason' => 'idempotency_collision'];
            }
            if ($this->rowDiffers('documentation_folder_audit_events', $row, self::COLUMNS['folder_audit_events'])) {
                $conflicts[] = ['collection' => 'folder_audit_events', 'id' => $row['id'], 'reason' => 'id_collision'];
            }
        }

        return $conflicts;
    }

    private function rowShapeIsValid(string $collection, array $row): bool
    {
        $actual = array_keys($row);
        $expected = self::COLUMNS[$collection];
        sort($actual);
        sort($expected);

        return $actual === $expected;
    }

    private function scopeRowMatches(array $row, array $scope): bool
    {
        if (($row['scope'] ?? null) !== $scope['scope'] || ($row['scope_owner_key'] ?? null) !== $scope['key']) {

            return false;
        }
        if ($scope['scope'] === 'personal') {

            return (string) ($row['owner_user_id'] ?? '') === (string) $scope['owner_user_id']
                && ($row['organization_id'] ?? null) === null;
        }

        return ($row['owner_user_id'] ?? null) === null
            && (string) ($row['organization_id'] ?? '') === (string) $scope['organization_id'];
    }

    private function rowDiffers(string $table, array $row, array $columns): bool
    {
        $existing = DB::table($table)->where('id', $row['id'] ?? null)->first();
        if ($existing === null) {

            return false;
        }
        foreach ($columns as $column) {
            if ((string) ($existing->{$column} ?? '') !== (string) ($row[$column] ?? '')) {

                return true;
            }
        }

        return false;
    }

    private function missingRows(string $table, string $key, array $rows, array $columns): array
    {

        return array_values(array_filter($rows, function (array $row) use ($table, $key): bool {
            if (DB::table($table)->where($key, $row[$key])->exists() === false) {

                return true;
            }

            return false;
        }));
    }

    private function insertRows(string $table, array $rows): void
    {
        if ($rows === []) {

            return;
        }

        DB::table($table)->insert(array_map(
            fn (array $row): array => array_intersect_key($row, array_flip(self::COLUMNS[$this->collectionForTable($table)])),
            $rows,
        ));
    }

    private function collectionForTable(string $table): string
    {

        return match ($table) {
            'documentation_folders' => 'folders',
            'documentation_documents' => 'documents',
            'documentation_revisions' => 'revisions',
            'documentation_audit_events' => 'document_audit_events',
            'documentation_folder_audit_events' => 'folder_audit_events',
        };
    }

    private function validUuid(mixed $value): bool
    {

        return is_string($value) && Str::isUuid($value);
    }

    private function canonicalJson(mixed $value): string
    {

        return json_encode($this->canonicalize($value), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    }

    private function canonicalize(mixed $value): mixed
    {
        if (is_array($value) === false) {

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

    private function scope(Request $request, bool $write, string $requested, ?string $organizationId): array
    {
        if ($requested === 'personal') {

            return [
                'scope' => 'personal',
                'owner_user_id' => $request->user()->id,
                'organization_id' => null,
                'key' => 'user:'.$request->user()->id,
            ];
        }
        if ($requested !== 'organization' || $organizationId === null) {
            abort(422);
        }
        $membershipQuery = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $request->user()->id)
            ->where('status', 'active');
        if ($write) {
            $membershipQuery->lockForUpdate();
        }
        $membership = $membershipQuery->first();
        if ($membership === null || ($write && in_array($membership->role, ['owner', 'admin'], true) === false)) {
            abort(403);
        }

        return [
            'scope' => 'organization',
            'owner_user_id' => null,
            'organization_id' => $organizationId,
            'key' => 'organization:'.$organizationId,
        ];
    }

    private function lockScope(array $scope): void
    {
        if ($scope['scope'] === 'personal') {
            DB::table('users')->where('id', $scope['owner_user_id'])->lockForUpdate()->first();

            return;
        }
        DB::table('organizations')->where('id', $scope['organization_id'])->lockForUpdate()->first();
    }

    private function invalid(string $code, string $message, array $details = []): JsonResponse
    {

        return response()->json(['error' => ['code' => $code, 'message' => $message, 'details' => $details]], 422);
    }

    private function conflict(string $code, string $message, array $details = []): JsonResponse
    {

        return response()->json(['error' => ['code' => $code, 'message' => $message, 'details' => $details]], 409);
    }

    private function tooLarge(int $actual, int $limit): JsonResponse
    {

        return response()->json([
            'error' => [
                'code' => 'documentation_backup_too_large',
                'message' => 'The documentation backup exceeds the supported v1 size or record limit. No data was truncated.',
                'details' => ['actual' => $actual, 'limit' => $limit],
            ],
        ], 413);
    }
}
