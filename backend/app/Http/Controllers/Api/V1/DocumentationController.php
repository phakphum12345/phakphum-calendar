<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class DocumentationController extends Controller
{
    private const MAX_CONTENT_BYTES = 2097152;

    public function index(Request $request): JsonResponse
    {
        $scope = $this->scope(
            $request,
            false,
            (string) $request->query('scope', 'personal'),
            $request->query('organization_id') === null ? null : (string) $request->query('organization_id'),
        );
        $query = DB::table('documentation_documents')
            ->where('scope', $scope['scope'])
            ->where('scope_owner_key', $scope['key'])
            ->whereNull('deleted_at');
        if ($request->filled('folder_path')) {
            $query->where('folder_path', $this->folderPath((string) $request->query('folder_path')));
        }
        if ($request->filled('q')) {
            $term = trim((string) $request->query('q'));
            if ($term !== '') {
                $query->where(fn ($builder) => $builder->where('title', 'like', '%'.$term.'%')
                    ->orWhere('filename', 'like', '%'.$term.'%'));
            }
        }
        $documents = $query->orderBy('folder_path')->orderBy('filename')
            ->paginate(min(max((int) $request->query('per_page', 30), 1), 100));

        return response()->json([
            'data' => $documents->getCollection()->map(fn (object $document): array => $this->metadata($document))->values(),
            'meta' => ['current_page' => $documents->currentPage(), 'last_page' => $documents->lastPage(),
                'per_page' => $documents->perPage(), 'total' => $documents->total()],
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'scope' => ['sometimes', 'in:personal,organization'],
            'organization_id' => ['required_if:scope,organization', 'nullable', 'uuid'],
            'folder_path' => ['sometimes', 'string', 'max:512'],
            'title' => ['required', 'string', 'max:200'],
            'filename' => ['required', 'string', 'max:160', 'regex:/^[^\\\\\/\x00-\x1F]+\.md$/i'],
            'content' => ['required', 'string'],
            'change_note' => ['sometimes', 'nullable', 'string', 'max:500'],
            'idempotency_key' => ['sometimes', 'nullable', 'string', 'max:128'],
        ]);
        $content = $this->validateContent($validated['content']);
        $scope = $this->scope(
            $request,
            true,
            $validated['scope'] ?? 'personal',
            $validated['organization_id'] ?? null,
        );
        $folder = $this->folderPath($validated['folder_path'] ?? '');
        $filename = trim($validated['filename']);
        $documentId = (string) Str::uuid();
        $revisionId = (string) Str::uuid();

        try {
            $document = DB::transaction(function () use (
                $request,
                $validated,
                $scope,
                $folder,
                $filename,
                $documentId,
                $revisionId,
                $content,
            ): ?object {
                $this->lockScope($scope);
                $this->scope(
                    $request,
                    true,
                    $scope['scope'],
                    $scope['organization_id'],
                );
                $duplicate = DB::table('documentation_documents')
                    ->where('scope_owner_key', $scope['key'])
                    ->where('folder_path', $folder)
                    ->whereRaw('lower(filename) = ?', [mb_strtolower($filename)])
                    ->whereNull('deleted_at')
                    ->exists();

                if ($duplicate) {
                    return null;
                }

                $folderId = $this->resolveFolderPath($request, $scope, $folder, $documentId);

                DB::table('documentation_documents')->insert([
                    'id' => $documentId,
                    'folder_id' => $folderId,
                    'scope' => $scope['scope'],
                    'owner_user_id' => $scope['owner_user_id'],
                    'organization_id' => $scope['organization_id'],
                    'scope_owner_key' => $scope['key'],
                    'folder_path' => $folder,
                    'title' => trim($validated['title']),
                    'filename' => $filename,
                    'filename_key' => mb_strtolower($filename),
                    'current_revision_id' => $revisionId,
                    'current_revision_number' => 1,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
                DB::table('documentation_revisions')->insert([
                    'id' => $revisionId,
                    'document_id' => $documentId,
                    'revision_number' => 1,
                    'content_sha256' => hash('sha256', $content),
                    'encrypted_content' => Crypt::encryptString($content),
                    'author_user_id' => $request->user()->id,
                    'change_note' => $validated['change_note'] ?? 'Initial import',
                    'idempotency_key' => $validated['idempotency_key'] ?? null,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);

                $created = DB::table('documentation_documents')->where('id', $documentId)->first();
                $this->appendAuditEvent($request, $scope['scope'], $scope['key'], $documentId, 'created', $revisionId, ['revision_number' => 1, 'sha256' => hash('sha256', $content)]);

                return $created;
            });

            if ($document === null) {
                return $this->conflict(
                    'document_name_conflict',
                    'A document with this filename already exists in this folder.',
                );
            }
        } catch (QueryException $exception) {
            if ($this->isUniqueViolation($exception)) {
                return $this->conflict(
                    'document_name_conflict',
                    'A document with this filename already exists in this folder.',
                );
            }

            throw $exception;
        }

        return response()->json(['data' => $this->withContent($document)], 201);
    }

    public function show(Request $request, string $documentId): JsonResponse
    {
        $document = $this->findAuthorized($request, $documentId, false);

        return $document === null ? $this->notFound() : response()->json(['data' => $this->withContent($document)]);
    }

    public function update(Request $request, string $documentId): JsonResponse
    {
        $validated = $request->validate([
            'expected_revision' => ['required', 'string', 'max:160'], 'content' => ['required', 'string'],
            'change_note' => ['sometimes', 'nullable', 'string', 'max:500'],
            'idempotency_key' => ['required', 'string', 'max:128'],
            'title' => ['sometimes', 'string', 'max:200'],
        ]);
        $content = $this->validateContent($validated['content']);
        $authorized = $this->findAuthorized($request, $documentId, true);
        if ($authorized === null) {
            return $this->notFound();
        }
        $scope = $this->scope($request, true, $authorized->scope, $authorized->organization_id);

        $result = DB::transaction(function () use ($request, $validated, $documentId, $content, $scope): array {
            $this->lockScope($scope);
            $scope = $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            $current = DB::table('documentation_documents')->where('id', $documentId)->lockForUpdate()->first();
            if ($current === null || $current->deleted_at !== null
                || hash_equals($current->scope_owner_key, $scope['key']) === false) {
                return ['status' => 'missing'];
            }
            $existing = DB::table('documentation_revisions')->where('document_id', $documentId)
                ->where('idempotency_key', $validated['idempotency_key'])->first();
            if ($existing !== null) {

                return hash_equals($existing->content_sha256, hash('sha256', $content))
                    ? ['status' => 'saved', 'document' => $current]
                    : ['status' => 'idempotency_conflict'];
            }
            if (hash_equals($this->revisionToken($current), $validated['expected_revision']) === false) {

                return ['status' => 'stale', 'document' => $current];
            }
            $revisionId = (string) Str::uuid();
            $number = (int) $current->current_revision_number + 1;
            DB::table('documentation_revisions')->insert([
                'id' => $revisionId, 'document_id' => $documentId, 'revision_number' => $number,
                'content_sha256' => hash('sha256', $content), 'encrypted_content' => Crypt::encryptString($content),
                'author_user_id' => $request->user()->id, 'change_note' => $validated['change_note'] ?? null,
                'idempotency_key' => $validated['idempotency_key'], 'created_at' => now(), 'updated_at' => now(),
            ]);
            DB::table('documentation_documents')->where('id', $documentId)->update([
                'title' => $validated['title'] ?? $current->title,
                'current_revision_id' => $revisionId, 'current_revision_number' => $number, 'updated_at' => now(),
            ]);
            $this->appendAuditEvent($request, $current->scope, $current->scope_owner_key, $documentId, 'updated', $revisionId, ['revision_number' => $number, 'sha256' => hash('sha256', $content)]);

            return ['status' => 'saved', 'document' => DB::table('documentation_documents')->where('id', $documentId)->first()];
        });
        if ($result['status'] === 'missing') {

            return $this->notFound();
        }
        if ($result['status'] === 'stale') {

            return $this->conflict('documentation_revision_conflict', 'The document changed after the supplied revision was read.', $result['document']);
        }
        if ($result['status'] === 'idempotency_conflict') {

            return $this->conflict('idempotency_key_conflict', 'This idempotency key was already used for different content.');
        }

        return response()->json(['data' => $this->withContent($result['document'])]);
    }

    public function revisions(Request $request, string $documentId): JsonResponse
    {
        if ($this->findAuthorized($request, $documentId, false) === null) {

            return $this->notFound();
        }
        $revisions = DB::table('documentation_revisions')->where('document_id', $documentId)
            ->orderByDesc('revision_number')->paginate(min(max((int) $request->query('per_page', 30), 1), 100));

        return response()->json([
            'data' => $revisions->getCollection()->map(fn (object $revision): array => [
                'id' => $revision->id, 'revision_number' => (int) $revision->revision_number,
                'sha256' => $revision->content_sha256, 'author_user_id' => (int) $revision->author_user_id,
                'change_note' => $revision->change_note, 'created_at' => $revision->created_at,
            ])->values(),
            'meta' => ['current_page' => $revisions->currentPage(), 'last_page' => $revisions->lastPage()],
        ]);
    }

    public function restore(Request $request, string $documentId): JsonResponse
    {
        $validated = $request->validate([
            'expected_revision' => ['required', 'string', 'max:160'], 'target_revision_id' => ['required', 'uuid'],
            'idempotency_key' => ['required', 'string', 'max:128'],
            'change_note' => ['sometimes', 'nullable', 'string', 'max:500'],
        ]);
        $authorized = $this->findAuthorized($request, $documentId, true);
        if ($authorized === null) {
            return $this->notFound();
        }
        $scope = $this->scope($request, true, $authorized->scope, $authorized->organization_id);
        $result = DB::transaction(function () use ($request, $validated, $documentId, $scope): array {
            $this->lockScope($scope);
            $scope = $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            $current = DB::table('documentation_documents')->where('id', $documentId)->lockForUpdate()->first();
            if ($current === null || $current->deleted_at !== null
                || hash_equals($current->scope_owner_key, $scope['key']) === false) {
                return ['status' => 'missing'];
            }
            $target = DB::table('documentation_revisions')->where('document_id', $documentId)
                ->where('id', $validated['target_revision_id'])->first();
            if ($target === null) {

                return ['status' => 'target_missing'];
            }
            $existing = DB::table('documentation_revisions')->where('document_id', $documentId)
                ->where('idempotency_key', $validated['idempotency_key'])->first();
            if ($existing !== null) {

                return hash_equals($existing->content_sha256, $target->content_sha256)
                    ? ['status' => 'saved', 'document' => $current]
                    : ['status' => 'idempotency_conflict'];
            }
            if (hash_equals($this->revisionToken($current), $validated['expected_revision']) === false) {

                return ['status' => 'stale', 'document' => $current];
            }
            $content = Crypt::decryptString($target->encrypted_content);
            $id = (string) Str::uuid();
            $number = (int) $current->current_revision_number + 1;
            DB::table('documentation_revisions')->insert([
                'id' => $id, 'document_id' => $documentId, 'revision_number' => $number,
                'content_sha256' => hash('sha256', $content), 'encrypted_content' => Crypt::encryptString($content),
                'author_user_id' => $request->user()->id, 'change_note' => $validated['change_note'] ?? 'Restored revision '.$target->revision_number,
                'idempotency_key' => $validated['idempotency_key'], 'created_at' => now(), 'updated_at' => now(),
            ]);
            DB::table('documentation_documents')->where('id', $documentId)->update([
                'current_revision_id' => $id, 'current_revision_number' => $number, 'updated_at' => now(),
            ]);
            $this->appendAuditEvent($request, $current->scope, $current->scope_owner_key, $documentId, 'restored', $id, ['revision_number' => $number, 'sha256' => hash('sha256', $content)]);

            return ['status' => 'saved', 'document' => DB::table('documentation_documents')->where('id', $documentId)->first()];
        });
        if ($result['status'] === 'missing' || $result['status'] === 'target_missing') {

            return $this->notFound();
        }
        if ($result['status'] === 'stale') {

            return $this->conflict('documentation_revision_conflict', 'The document changed after the supplied revision was read.', $result['document']);
        }
        if ($result['status'] === 'idempotency_conflict') {

            return $this->conflict('idempotency_key_conflict', 'This idempotency key was already used for a different restore.');
        }

        return response()->json(['data' => $this->withContent($result['document'])]);
    }

    public function destroy(Request $request, string $documentId): JsonResponse
    {
        $validated = $request->validate([
            'expected_revision' => ['required', 'string', 'max:160'],
        ]);
        $authorized = $this->findAuthorized($request, $documentId, true);
        if ($authorized === null) {
            return $this->notFound();
        }
        $scope = $this->scope($request, true, $authorized->scope, $authorized->organization_id);

        $result = DB::transaction(function () use ($request, $documentId, $validated, $scope): array {
            $this->lockScope($scope);
            $scope = $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            $document = DB::table('documentation_documents')
                ->where('id', $documentId)
                ->lockForUpdate()
                ->first();
            if ($document === null || $document->deleted_at !== null
                || hash_equals($document->scope_owner_key, $scope['key']) === false) {
                return ['status' => 'missing'];
            }
            if (hash_equals($this->revisionToken($document), $validated['expected_revision']) === false) {
                return ['status' => 'stale', 'document' => $document];
            }
            DB::table('documentation_documents')
                ->where('id', $documentId)
                ->where('current_revision_id', $document->current_revision_id)
                ->whereNull('deleted_at')
                ->update([
                    'deleted_at' => now(),
                    'filename_key' => null,
                    'updated_at' => now(),
                ]);
            $this->appendAuditEvent($request, $scope['scope'], $scope['key'], $documentId, 'deleted', $document->current_revision_id, ['revision_number' => (int) $document->current_revision_number]);

            return ['status' => 'deleted'];
        });

        if ($result['status'] === 'missing') {
            return $this->notFound();
        }
        if ($result['status'] === 'stale') {
            return $this->conflict(
                'documentation_revision_conflict',
                'The document changed before it could be deleted.',
                $result['document'],
            );
        }

        return response()->json([
            'data' => ['id' => $documentId, 'state' => 'deleted'],
        ]);
    }

    public function activity(Request $request, string $documentId): JsonResponse
    {
        $document = $this->findAuthorized($request, $documentId, false, true);
        if ($document === null) {
            return $this->notFound();
        }

        $events = DB::table('documentation_audit_events')
            ->where('document_id', $documentId)
            ->where('scope_owner_key', $document->scope_owner_key)
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->paginate(min(max((int) $request->query('per_page', 30), 1), 100));

        return response()->json([
            'data' => $events->getCollection()->map(fn (object $event): array => [
                'id' => $event->id,
                'action' => $event->action,
                'actor_user_id' => (int) $event->actor_user_id,
                'revision_id' => $event->revision_id,
                'request_id' => $event->request_id,
                'metadata' => json_decode($event->metadata ?? '{}', true) ?: [],
                'created_at' => $event->created_at,
            ])->values(),
            'meta' => ['current_page' => $events->currentPage(), 'last_page' => $events->lastPage(),
                'per_page' => $events->perPage(), 'total' => $events->total()],
        ]);
    }

    private function appendAuditEvent(
        Request $request,
        string $scope,
        string $scopeOwnerKey,
        string $documentId,
        string $action,
        ?string $revisionId,
        array $metadata = [],
    ): void {
        $requestId = $request->attributes->get('request_id');
        if (! is_string($requestId) || strlen($requestId) > 128) {
            $requestId = null;
        }

        DB::table('documentation_audit_events')->insert([
            'scope' => $scope,
            'scope_owner_key' => $scopeOwnerKey,
            'actor_user_id' => $request->user()->id,
            'document_id' => $documentId,
            'revision_id' => $revisionId,
            'action' => $action,
            'request_id' => $requestId,
            'metadata' => json_encode($metadata, JSON_THROW_ON_ERROR),
            'created_at' => now(),
        ]);
    }

    private function resolveFolderPath(Request $request, array $scope, string $path, string $documentId): ?string
    {
        if ($path === '') {
            return null;
        }

        $parentId = null;
        $currentPath = '';
        foreach (explode('/', $path) as $segment) {
            $currentPath = $currentPath === '' ? $segment : $currentPath.'/'.$segment;
            $parentKey = $parentId ?? 'root';
            $folder = DB::table('documentation_folders')
                ->where('scope_owner_key', $scope['key'])
                ->whereRaw(DB::connection()->getDriverName() === 'mysql' ? 'BINARY path = ?' : 'path = ?', [$currentPath])
                ->whereNull('deleted_at')
                ->first();

            if ($folder === null) {
                $nameCollision = DB::table('documentation_folders')
                    ->where('scope_owner_key', $scope['key'])
                    ->where('parent_key', $parentKey)
                    ->where('name_key', mb_strtolower($segment))
                    ->whereNull('deleted_at')
                    ->first();
                if ($nameCollision !== null) {
                    throw ValidationException::withMessages([
                        'folder_path' => ['A folder with this name already exists with different capitalization.'],
                    ]);
                }
                $folderId = (string) Str::uuid();
                DB::table('documentation_folders')->insert([
                    'id' => $folderId,
                    'scope' => $scope['scope'],
                    'owner_user_id' => $scope['owner_user_id'],
                    'organization_id' => $scope['organization_id'],
                    'scope_owner_key' => $scope['key'],
                    'parent_id' => $parentId,
                    'parent_key' => $parentKey,
                    'name' => $segment,
                    'name_key' => mb_strtolower($segment),
                    'path' => $currentPath,
                    'version' => 1,
                    'created_by' => $request->user()->id,
                    'updated_by' => $request->user()->id,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
                $requestHash = hash('sha256', json_encode([
                    'folder_id' => $folderId,
                    'path' => $currentPath,
                    'source_document_id' => $documentId,
                ], JSON_THROW_ON_ERROR));
                DB::table('documentation_folder_audit_events')->insert([
                    'scope' => $scope['scope'],
                    'scope_owner_key' => $scope['key'],
                    'actor_user_id' => $request->user()->id,
                    'folder_id' => $folderId,
                    'action' => 'created_from_import',
                    'idempotency_key' => 'document-import:'.$documentId.':'.$folderId,
                    'request_sha256' => $requestHash,
                    'request_id' => $request->attributes->get('request_id'),
                    'metadata' => json_encode([
                        'path' => $currentPath,
                        'source_document_id' => $documentId,
                    ], JSON_THROW_ON_ERROR),
                    'created_at' => now(),
                ]);
                $parentId = $folderId;
            } else {
                $parentId = $folder->id;
            }
        }

        return $parentId;
    }

    private function lockScope(array $scope): void
    {
        if ($scope['scope'] === 'personal') {
            DB::table('users')->where('id', $scope['owner_user_id'])->lockForUpdate()->first();

            return;
        }

        DB::table('organizations')->where('id', $scope['organization_id'])->lockForUpdate()->first();
    }

    private function scope(Request $request, bool $write, string $requested = 'personal', ?string $organizationId = null): array
    {
        if ($requested === 'personal') {

            return [
                'scope' => 'personal', 'owner_user_id' => $request->user()->id,
                'organization_id' => null, 'key' => 'user:'.$request->user()->id,
            ];
        }
        $membershipQuery = DB::table('organization_memberships')->where('organization_id', $organizationId)
            ->where('user_id', $request->user()->id)->where('status', 'active');
        if ($write) {
            $membershipQuery->lockForUpdate();
        }
        $membership = $membershipQuery->first();
        if ($membership === null) {
            abort(403);
        }
        if ($write && in_array($membership->role, ['owner', 'admin'], true) === false) {
            abort(403);
        }

        return ['scope' => 'organization', 'owner_user_id' => null,
            'organization_id' => $organizationId, 'key' => 'organization:'.$organizationId];
    }

    private function findAuthorized(Request $request, string $id, bool $write, bool $includeDeleted = false): ?object
    {
        $document = DB::table('documentation_documents')->where('id', $id)
            ->when($includeDeleted === false, fn ($query) => $query->whereNull('deleted_at'))
            ->first();
        if ($document === null) {

            return null;
        }
        $scope = $this->scope($request, $write, $document->scope, $document->organization_id);

        return hash_equals($document->scope_owner_key, $scope['key']) ? $document : null;
    }

    private function validateContent(string $content): string
    {
        if (mb_check_encoding($content, 'UTF-8') === false) {

            throw ValidationException::withMessages(['content' => ['Markdown content must be valid UTF-8.']]);
        }
        if (strlen($content) > self::MAX_CONTENT_BYTES) {

            throw ValidationException::withMessages(['content' => ['Markdown content must not exceed 2 MiB.']]);
        }
        if (trim($content) === '') {

            throw ValidationException::withMessages(['content' => ['Markdown content must not be empty.']]);
        }

        return $content;
    }

    private function folderPath(string $path): string
    {
        $path = trim(str_replace('\\', '/', $path), '/');
        if ($path === '') {

            return '';
        }
        foreach (explode('/', $path) as $segment) {
            if ($segment === '' || $segment === '.' || $segment === '..' || preg_match('/[\x00-\x1F]/u', $segment)) {

                throw ValidationException::withMessages(['folder_path' => ['Folder path contains an invalid segment.']]);
            }
        }

        return implode('/', explode('/', $path));
    }

    private function metadata(object $document): array
    {
        return ['id' => $document->id, 'scope' => $document->scope, 'organization_id' => $document->organization_id,
            'folder_path' => $document->folder_path, 'title' => $document->title, 'filename' => $document->filename,
            'revision_id' => $document->current_revision_id, 'revision_number' => (int) $document->current_revision_number,
            'revision' => $this->revisionToken($document), 'updated_at' => $document->updated_at];
    }

    private function withContent(object $document): array
    {
        $revision = DB::table('documentation_revisions')->where('id', $document->current_revision_id)->first();

        return $this->metadata($document) + ['content' => $revision === null ? null : Crypt::decryptString($revision->encrypted_content),
            'sha256' => $revision?->content_sha256];
    }

    private function revisionToken(object $document): string
    {
        $revision = DB::table('documentation_revisions')->where('id', $document->current_revision_id)->first();

        return 'v'.$document->current_revision_number.':'.($revision?->content_sha256 ?? str_repeat('0', 64));
    }

    private function conflict(string $code, string $message, ?object $current = null): JsonResponse
    {
        return response()->json(['error' => ['code' => $code, 'message' => $message],
            'current_revision' => $current === null ? null : $this->revisionToken($current)], 409);
    }

    private function notFound(): JsonResponse
    {
        return response()->json(['error' => ['code' => 'documentation_not_found', 'message' => 'The requested document was not found.']], 404);
    }

    private function isUniqueViolation(QueryException $exception): bool
    {
        $state = $exception->errorInfo[0] ?? (string) $exception->getCode();
        $driver = (int) ($exception->errorInfo[1] ?? 0);

        return $state === '23505' || ($state === '23000' && in_array($driver, [19, 1062, 2601, 2627], true));
    }
}
