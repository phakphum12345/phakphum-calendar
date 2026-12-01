<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class DocumentationFolderController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'scope' => ['sometimes', 'in:personal,organization'],
            'organization_id' => ['required_if:scope,organization', 'nullable', 'uuid'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:500'],
        ]);
        $scope = $this->scope(
            $request,
            false,
            $validated['scope'] ?? 'personal',
            $validated['organization_id'] ?? null,
        );
        $folders = DB::table('documentation_folders')
            ->where('scope_owner_key', $scope['key'])
            ->whereNull('deleted_at')
            ->orderBy('path')
            ->paginate(min(max((int) ($validated['per_page'] ?? 200), 1), 500));

        return response()->json([
            'data' => $folders->getCollection()->map(fn (object $folder): array => $this->folderData($folder))->values(),
            'meta' => ['current_page' => $folders->currentPage(), 'last_page' => $folders->lastPage(),
                'per_page' => $folders->perPage(), 'total' => $folders->total()],
        ]);
    }

    public function tree(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'scope' => ['sometimes', 'in:personal,organization'],
            'organization_id' => ['required_if:scope,organization', 'nullable', 'uuid'],
            'parent_id' => ['sometimes', 'nullable', 'uuid'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
            'q' => ['sometimes', 'nullable', 'string', 'max:200'],
        ]);
        $scope = $this->scope(
            $request,
            false,
            $validated['scope'] ?? 'personal',
            $validated['organization_id'] ?? null,
        );
        $parentId = $validated['parent_id'] ?? null;
        $parent = null;
        if ($parentId !== null) {
            $parent = $this->findFolder($parentId, $scope['key']);
            if ($parent === null) {
                return $this->notFound();
            }
        }

        $folders = DB::table('documentation_folders')
            ->where('scope_owner_key', $scope['key'])
            ->whereNull('deleted_at')
            ->when($parentId === null,
                fn ($query) => $query->whereNull('parent_id'),
                fn ($query) => $query->where('parent_id', $parentId))
            ->orderBy('name_key')
            ->orderBy('name')
            ->get()
            ->map(fn (object $folder): array => $this->folderData($folder))
            ->values();

        $documents = DB::table('documentation_documents')
            ->where('scope_owner_key', $scope['key'])
            ->whereNull('deleted_at')
            ->when(trim((string) ($validated['q'] ?? '')) !== '', function ($query) use ($validated): void {
                $term = trim((string) $validated['q']);
                $query->where(fn ($builder) => $builder->where('title', 'like', '%'.$term.'%')
                    ->orWhere('filename', 'like', '%'.$term.'%'));
            })
            ->when($parentId === null,
                fn ($query) => $query->whereNull('folder_id'),
                fn ($query) => $query->where('folder_id', $parentId))
            ->orderBy('filename')
            ->paginate(min(max((int) ($validated['per_page'] ?? 30), 1), 100));

        return response()->json([
            'data' => [
                'parent' => $parent === null ? null : $this->folderData($parent),
                'folders' => $folders,
                'documents' => $documents->getCollection()->map(fn (object $document): array => [
                    'id' => $document->id,
                    'title' => $document->title,
                    'filename' => $document->filename,
                    'folder_id' => $document->folder_id,
                    'folder_path' => $document->folder_path,
                    'revision_number' => (int) $document->current_revision_number,
                    'updated_at' => $document->updated_at,
                ])->values(),
            ],
            'meta' => [
                'current_page' => $documents->currentPage(),
                'last_page' => $documents->lastPage(),
                'per_page' => $documents->perPage(),
                'total' => $documents->total(),
            ],
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'scope' => ['sometimes', 'in:personal,organization'],
            'organization_id' => ['required_if:scope,organization', 'nullable', 'uuid'],
            'parent_id' => ['sometimes', 'nullable', 'uuid'],
            'name' => ['required', 'string', 'max:128'],
            'idempotency_key' => ['required', 'string', 'min:1', 'max:128'],
        ]);
        $name = $this->normalizeName($validated['name']);
        $scope = $this->scope(
            $request,
            true,
            $validated['scope'] ?? 'personal',
            $validated['organization_id'] ?? null,
        );
        $requestHash = hash('sha256', json_encode([
            'scope' => $scope['scope'],
            'scope_owner_key' => $scope['key'],
            'parent_id' => $validated['parent_id'] ?? null,
            'name' => $name,
        ], JSON_THROW_ON_ERROR));

        $result = DB::transaction(function () use ($request, $validated, $scope, $name, $requestHash): array {
            $this->lockScope($scope);
            $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            $replay = $this->idempotencyReplay($scope['key'], $validated['idempotency_key'], $requestHash);
            if ($replay !== null) {
                return $replay;
            }

            $parentId = $validated['parent_id'] ?? null;
            $parent = $parentId === null ? null : $this->findFolder($parentId, $scope['key']);
            if ($parentId !== null && $parent === null) {
                return ['status' => 'missing'];
            }
            $parentKey = $parentId ?? 'root';
            $path = $parent === null ? $name : $parent->path.'/'.$name;
            $this->validatePathLength($path);
            $duplicate = DB::table('documentation_folders')
                ->where('scope_owner_key', $scope['key'])
                ->where('parent_key', $parentKey)
                ->where('name_key', mb_strtolower($name))
                ->whereNull('deleted_at')
                ->exists();
            if ($duplicate) {
                return ['status' => 'name_conflict'];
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
                'name' => $name,
                'name_key' => mb_strtolower($name),
                'path' => $path,
                'version' => 1,
                'created_by' => $request->user()->id,
                'updated_by' => $request->user()->id,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
            $this->appendAuditEvent(
                $request,
                $scope,
                $folderId,
                'created',
                $validated['idempotency_key'],
                $requestHash,
                ['name' => $name, 'parent_id' => $parentId, 'path' => $path],
            );

            return ['status' => 'created', 'folder_id' => $folderId];
        });

        if ($result['status'] === 'missing') {
            return $this->notFound();
        }
        if ($result['status'] === 'name_conflict') {
            return $this->conflict('documentation_folder_name_conflict', 'A folder with this name already exists in the selected parent.');
        }
        if ($result['status'] === 'idempotency_conflict') {
            return $this->conflict('idempotency_key_conflict', 'This idempotency key was already used for a different folder operation.');
        }
        $folder = $this->findFolder($result['folder_id'], $scope['key'], true);

        return response()->json(['data' => $this->folderData($folder)], $result['status'] === 'created' ? 201 : 200);
    }

    public function update(Request $request, string $folderId): JsonResponse
    {
        $validated = $request->validate([
            'expected_version' => ['required', 'integer', 'min:1'],
            'name' => ['sometimes', 'string', 'max:128'],
            'parent_id' => ['sometimes', 'nullable', 'uuid'],
            'idempotency_key' => ['required', 'string', 'min:1', 'max:128'],
        ]);
        if (array_key_exists('name', $validated) === false && array_key_exists('parent_id', $validated) === false) {
            throw ValidationException::withMessages(['name' => ['Provide a new name or parent_id.']]);
        }

        $current = $this->authorizedFolder($request, $folderId, true);
        if ($current === null) {
            return $this->notFound();
        }
        $name = array_key_exists('name', $validated) ? $this->normalizeName($validated['name']) : $current->name;
        $scope = $this->scope($request, true, $current->scope, $current->organization_id);
        $targetParentId = array_key_exists('parent_id', $validated) ? $validated['parent_id'] : $current->parent_id;
        $requestHash = hash('sha256', json_encode([
            'folder_id' => $folderId,
            'expected_version' => (int) $validated['expected_version'],
            'name' => $name,
            'parent_id' => $targetParentId,
        ], JSON_THROW_ON_ERROR));

        $result = DB::transaction(function () use ($request, $validated, $folderId, $scope, $name, $targetParentId, $requestHash): array {
            $this->lockScope($scope);
            $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            $replay = $this->idempotencyReplay($scope['key'], $validated['idempotency_key'], $requestHash);
            if ($replay !== null) {
                return $replay;
            }
            $folder = DB::table('documentation_folders')->where('id', $folderId)
                ->where('scope_owner_key', $scope['key'])->whereNull('deleted_at')->lockForUpdate()->first();
            if ($folder === null) {
                return ['status' => 'missing'];
            }
            if ((int) $folder->version !== (int) $validated['expected_version']) {
                return ['status' => 'stale', 'folder' => $folder];
            }

            $parent = $targetParentId === null ? null : $this->findFolder($targetParentId, $scope['key']);
            if ($targetParentId !== null && $parent === null) {
                return ['status' => 'missing'];
            }
            $cursor = $parent;
            while ($cursor !== null) {
                if ($cursor->id === $folderId) {
                    return ['status' => 'cycle'];
                }
                $cursor = $cursor->parent_id === null
                    ? null
                    : $this->findFolder($cursor->parent_id, $scope['key'], true);
            }

            $parentKey = $targetParentId ?? 'root';
            $duplicate = DB::table('documentation_folders')
                ->where('scope_owner_key', $scope['key'])
                ->where('parent_key', $parentKey)
                ->where('name_key', mb_strtolower($name))
                ->where('id', '<>', $folderId)
                ->whereNull('deleted_at')
                ->exists();
            if ($duplicate) {
                return ['status' => 'name_conflict'];
            }
            $newPath = $parent === null ? $name : $parent->path.'/'.$name;
            $this->validatePathLength($newPath);

            $oldPath = $folder->path;
            DB::table('documentation_folders')->where('id', $folderId)->update([
                'parent_id' => $targetParentId,
                'parent_key' => $parentKey,
                'name' => $name,
                'name_key' => mb_strtolower($name),
                'path' => $newPath,
                'version' => (int) $folder->version + 1,
                'updated_by' => $request->user()->id,
                'updated_at' => now(),
            ]);
            $this->refreshDescendantPaths($request, $scope, $folderId, $validated['idempotency_key'], $requestHash);
            DB::table('documentation_documents')->where('folder_id', $folderId)->update([
                'folder_path' => $newPath,
                'updated_at' => now(),
            ]);
            $this->appendAuditEvent(
                $request,
                $scope,
                $folderId,
                'updated',
                $validated['idempotency_key'],
                $requestHash,
                ['old_path' => $oldPath, 'new_path' => $newPath, 'old_parent_id' => $folder->parent_id, 'new_parent_id' => $targetParentId],
            );

            return ['status' => 'saved', 'folder_id' => $folderId];
        });

        if ($result['status'] === 'missing') {
            return $this->notFound();
        }
        if ($result['status'] === 'name_conflict') {
            return $this->conflict('documentation_folder_name_conflict', 'A folder with this name already exists in the selected parent.');
        }
        if ($result['status'] === 'idempotency_conflict') {
            return $this->conflict('idempotency_key_conflict', 'This idempotency key was already used for a different folder operation.');
        }
        if ($result['status'] === 'cycle') {
            return $this->conflict('documentation_folder_cycle', 'A folder cannot be moved into itself or one of its descendants.');
        }
        if ($result['status'] === 'stale') {
            return $this->conflict('documentation_folder_version_conflict', 'The folder changed after it was read.', $result['folder']);
        }
        $folder = $this->findFolder($result['folder_id'], $scope['key'], true);

        return response()->json(['data' => $this->folderData($folder)]);
    }

    public function destroy(Request $request, string $folderId): JsonResponse
    {
        $validated = $request->validate([
            'expected_version' => ['required', 'integer', 'min:1'],
            'idempotency_key' => ['required', 'string', 'min:1', 'max:128'],
        ]);
        $current = $this->authorizedFolder($request, $folderId, true, true);
        if ($current === null) {
            return $this->notFound();
        }
        $scope = $this->scope($request, true, $current->scope, $current->organization_id);
        $requestHash = hash('sha256', json_encode([
            'folder_id' => $folderId,
            'expected_version' => (int) $validated['expected_version'],
        ], JSON_THROW_ON_ERROR));

        $result = DB::transaction(function () use ($request, $validated, $folderId, $scope, $requestHash): array {
            $this->lockScope($scope);
            $this->scope($request, true, $scope['scope'], $scope['organization_id']);
            $replay = $this->idempotencyReplay($scope['key'], $validated['idempotency_key'], $requestHash);
            if ($replay !== null) {
                return $replay;
            }
            $folder = DB::table('documentation_folders')->where('id', $folderId)
                ->where('scope_owner_key', $scope['key'])->whereNull('deleted_at')->lockForUpdate()->first();
            if ($folder === null) {
                return ['status' => 'missing'];
            }
            if ((int) $folder->version !== (int) $validated['expected_version']) {
                return ['status' => 'stale', 'folder' => $folder];
            }
            $children = DB::table('documentation_folders')->where('parent_id', $folderId)->whereNull('deleted_at')->count();
            $documents = DB::table('documentation_documents')->where('folder_id', $folderId)->whereNull('deleted_at')->count();
            if ($children > 0 || $documents > 0) {
                return ['status' => 'not_empty', 'children' => $children, 'documents' => $documents];
            }

            DB::table('documentation_folders')->where('id', $folderId)->update([
                'deleted_at' => now(),
                'name_key' => null,
                'parent_key' => 'deleted',
                'path' => '__deleted__/'.$folderId,
                'version' => (int) $folder->version + 1,
                'updated_by' => $request->user()->id,
                'updated_at' => now(),
            ]);
            $this->appendAuditEvent(
                $request,
                $scope,
                $folderId,
                'deleted',
                $validated['idempotency_key'],
                $requestHash,
                ['path' => $folder->path],
            );

            return ['status' => 'deleted', 'folder_id' => $folderId];
        });

        if ($result['status'] === 'missing') {
            return $this->notFound();
        }
        if ($result['status'] === 'idempotency_conflict') {
            return $this->conflict('idempotency_key_conflict', 'This idempotency key was already used for a different folder operation.');
        }
        if ($result['status'] === 'stale') {
            return $this->conflict('documentation_folder_version_conflict', 'The folder changed after it was read.', $result['folder']);
        }
        if ($result['status'] === 'not_empty') {
            return $this->conflict('documentation_folder_not_empty', 'Move or delete child folders and documents before deleting this folder.', [
                'child_folders' => $result['children'],
                'documents' => $result['documents'],
            ]);
        }

        return response()->json(['data' => ['id' => $folderId, 'state' => 'deleted']]);
    }

    public function activity(Request $request, string $folderId): JsonResponse
    {
        $folder = DB::table('documentation_folders')->where('id', $folderId)->first();
        if ($folder === null) {
            return $this->notFound();
        }
        $scope = $this->scope($request, false, $folder->scope, $folder->organization_id);
        if (hash_equals($folder->scope_owner_key, $scope['key']) === false) {
            return $this->notFound();
        }
        $events = DB::table('documentation_folder_audit_events')
            ->where('folder_id', $folderId)
            ->where('scope_owner_key', $scope['key'])
            ->orderByDesc('id')
            ->paginate(min(max((int) $request->query('per_page', 30), 1), 100));

        return response()->json([
            'data' => $events->getCollection()->map(fn (object $event): array => [
                'id' => $event->id,
                'action' => $event->action,
                'actor_user_id' => (int) $event->actor_user_id,
                'request_id' => $event->request_id,
                'metadata' => json_decode($event->metadata ?? '{}', true) ?: [],
                'created_at' => $event->created_at,
            ])->values(),
            'meta' => ['current_page' => $events->currentPage(), 'last_page' => $events->lastPage(),
                'per_page' => $events->perPage(), 'total' => $events->total()],
        ]);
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
                'scope' => 'personal',
                'owner_user_id' => $request->user()->id,
                'organization_id' => null,
                'key' => 'user:'.$request->user()->id,
            ];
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

    private function authorizedFolder(Request $request, string $folderId, bool $write, bool $includeDeleted = false): ?object
    {
        $folder = $this->findFolder($folderId, null, $includeDeleted);
        if ($folder === null) {
            return null;
        }
        $scope = $this->scope($request, $write, $folder->scope, $folder->organization_id);

        return hash_equals($folder->scope_owner_key, $scope['key']) ? $folder : null;
    }

    private function findFolder(string $folderId, ?string $scopeOwnerKey = null, bool $includeDeleted = false): ?object
    {
        return DB::table('documentation_folders')
            ->where('id', $folderId)
            ->when($scopeOwnerKey !== null, fn ($query) => $query->where('scope_owner_key', $scopeOwnerKey))
            ->when($includeDeleted === false, fn ($query) => $query->whereNull('deleted_at'))
            ->first();
    }

    private function normalizeName(string $name): string
    {
        $name = trim($name);
        if ($name === '' || $name === '.' || $name === '..'
            || str_contains($name, '/') || str_contains($name, '\\')
            || preg_match('/[\x00-\x1F]/u', $name) === 1) {
            throw ValidationException::withMessages(['name' => ['Folder name is empty or contains a path/control character.']]);
        }

        return $name;
    }

    private function validatePathLength(string $path): void
    {
        if (mb_strlen($path) > 512) {
            throw ValidationException::withMessages(['name' => ['The resulting folder path exceeds 512 characters.']]);
        }
    }

    private function refreshDescendantPaths(Request $request, array $scope, string $folderId, string $idempotencyKey, string $requestHash): void
    {
        $queue = [$folderId];
        while ($queue !== []) {
            $parentId = array_shift($queue);
            $parent = DB::table('documentation_folders')->where('id', $parentId)
                ->where('scope_owner_key', $scope['key'])->whereNull('deleted_at')->first();
            if ($parent === null) {
                continue;
            }
            $children = DB::table('documentation_folders')->where('parent_id', $parentId)
                ->where('scope_owner_key', $scope['key'])->whereNull('deleted_at')->get();
            foreach ($children as $child) {
                $oldPath = $child->path;
                $path = $parent->path.'/'.$child->name;
                $this->validatePathLength($path);
                DB::table('documentation_folders')->where('id', $child->id)->update([
                    'path' => $path,
                    'version' => (int) $child->version + 1,
                    'updated_at' => now(),
                ]);
                DB::table('documentation_documents')->where('folder_id', $child->id)->update([
                    'folder_path' => $path,
                    'updated_at' => now(),
                ]);
                $this->appendAuditEvent(
                    $request,
                    $scope,
                    $child->id,
                    'path_rebased',
                    hash('sha256', $idempotencyKey.':'.$child->id),
                    hash('sha256', $requestHash.':'.$child->id.':'.$path),
                    ['old_path' => $oldPath, 'new_path' => $path, 'ancestor_folder_id' => $folderId],
                );
                $queue[] = $child->id;
            }
        }
    }

    private function idempotencyReplay(string $scopeOwnerKey, string $idempotencyKey, string $requestHash): ?array
    {
        $event = DB::table('documentation_folder_audit_events')
            ->where('scope_owner_key', $scopeOwnerKey)
            ->where('idempotency_key', $idempotencyKey)
            ->first();
        if ($event === null) {
            return null;
        }

        return hash_equals($event->request_sha256, $requestHash)
            ? ['status' => 'replayed', 'folder_id' => $event->folder_id]
            : ['status' => 'idempotency_conflict'];
    }

    private function appendAuditEvent(
        Request $request,
        array $scope,
        string $folderId,
        string $action,
        string $idempotencyKey,
        string $requestHash,
        array $metadata,
    ): void {
        $requestId = $request->attributes->get('request_id');
        if (is_string($requestId) === false || strlen($requestId) > 128) {
            $requestId = null;
        }
        DB::table('documentation_folder_audit_events')->insert([
            'scope' => $scope['scope'],
            'scope_owner_key' => $scope['key'],
            'actor_user_id' => $request->user()->id,
            'folder_id' => $folderId,
            'action' => $action,
            'idempotency_key' => $idempotencyKey,
            'request_sha256' => $requestHash,
            'request_id' => $requestId,
            'metadata' => json_encode($metadata, JSON_THROW_ON_ERROR),
            'created_at' => now(),
        ]);
    }

    private function folderData(object $folder): array
    {
        return [
            'id' => $folder->id,
            'parent_id' => $folder->parent_id,
            'name' => $folder->name,
            'path' => $folder->path,
            'version' => (int) $folder->version,
            'updated_at' => $folder->updated_at,
        ];
    }

    private function conflict(string $code, string $message, object|array|null $current = null): JsonResponse
    {
        return response()->json([
            'error' => ['code' => $code, 'message' => $message],
            'current' => $current === null ? null : (is_object($current) ? $this->folderData($current) : $current),
        ], 409);
    }

    private function notFound(): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'documentation_folder_not_found', 'message' => 'The requested folder was not found.'],
        ], 404);
    }
}
