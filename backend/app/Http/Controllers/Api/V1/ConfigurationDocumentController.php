<?php

namespace App\Http\Controllers\Api\V1;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ConfigurationDocumentController
{
    private const MAX_PAYLOAD_BYTES = 65536;

    public function showPersonal(Request $request, string $configKey): JsonResponse
    {
        return $this->showDocument('personal', (string) $request->user()->id, $configKey);
    }

    public function updatePersonal(Request $request, string $configKey): JsonResponse
    {
        return DB::transaction(function () use ($request, $configKey): JsonResponse {
            DB::table('users')->where('id', $request->user()->id)->lockForUpdate()->first();

            return $this->writeDocument(
                $request,
                'personal',
                (string) $request->user()->id,
                $configKey,
                null,
            );
        });
    }

    public function personalRevisions(Request $request, string $configKey): JsonResponse
    {
        return $this->showRevisions($request, 'personal', (string) $request->user()->id, $configKey);
    }

    public function showOrganization(Request $request, string $organizationId, string $configKey): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId, $configKey): JsonResponse {
            $this->lockOrganizationMembership($request, $organizationId, false, false);

            return $this->showDocument('organization', $organizationId, $configKey);
        });
    }

    public function updateOrganization(Request $request, string $organizationId, string $configKey): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId, $configKey): JsonResponse {
            $this->lockOrganizationMembership($request, $organizationId, true, true);

            return $this->writeDocument(
                $request,
                'organization',
                $organizationId,
                $configKey,
                $organizationId,
            );
        });
    }

    public function organizationRevisions(Request $request, string $organizationId, string $configKey): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId, $configKey): JsonResponse {
            $this->lockOrganizationMembership($request, $organizationId, false, false);

            return $this->showRevisions($request, 'organization', $organizationId, $configKey);
        });
    }

    private function showDocument(string $scopeType, string $scopeId, string $configKey): JsonResponse
    {
        $document = DB::table('configuration_documents')
            ->where('scope_type', $scopeType)
            ->where('scope_id', $scopeId)
            ->where('config_key', $configKey)
            ->first();

        if ($document === null) {
            return response()->json(['data' => [
                'scope_type' => $scopeType,
                'scope_id' => $scopeId,
                'config_key' => $configKey,
                'schema_version' => 1,
                'version' => 0,
                'payload' => null,
                'effective_from' => null,
                'effective_to' => null,
            ]]);
        }

        return response()->json(['data' => $this->documentData($document)]);
    }

    private function showRevisions(
        Request $request,
        string $scopeType,
        string $scopeId,
        string $configKey,
    ): JsonResponse {
        $validated = $request->validate([
            'before_version' => ['sometimes', 'integer', 'min:1'],
            'limit' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $document = DB::table('configuration_documents')
            ->where('scope_type', $scopeType)
            ->where('scope_id', $scopeId)
            ->where('config_key', $configKey)
            ->first();

        if ($document === null) {
            return response()->json([
                'data' => [],
                'meta' => ['has_more' => false, 'next_before_version' => null],
            ]);
        }

        $limit = (int) ($validated['limit'] ?? 100);
        $query = DB::table('configuration_document_revisions')
            ->where('document_id', $document->id)
            ->orderByDesc('version');
        if (isset($validated['before_version'])) {
            $query->where('version', '<', (int) $validated['before_version']);
        }

        $revisions = $query->limit($limit + 1)->get();
        $hasMore = $revisions->count() > $limit;
        if ($hasMore) {
            $revisions->pop();
        }
        $nextBeforeVersion = $hasMore && $revisions->isNotEmpty()
            ? (int) $revisions->last()->version
            : null;

        return response()->json([
            'data' => $revisions->map(fn (object $revision): array => [
                'version' => (int) $revision->version,
                'schema_version' => (int) $revision->schema_version,
                'payload' => json_decode($revision->payload, true, 512, JSON_THROW_ON_ERROR),
                'previous_payload' => $revision->previous_payload === null
                    ? null
                    : json_decode($revision->previous_payload, true, 512, JSON_THROW_ON_ERROR),
                'effective_from' => $revision->effective_from,
                'effective_to' => $revision->effective_to,
                'actor_user_id' => (string) $revision->actor_user_id,
                'created_at' => $revision->created_at,
            ])->all(),
            'meta' => [
                'has_more' => $hasMore,
                'next_before_version' => $nextBeforeVersion,
            ],
        ]);
    }

    private function writeDocument(
        Request $request,
        string $scopeType,
        string $scopeId,
        string $configKey,
        ?string $organizationId,
    ): JsonResponse {
        $validated = $request->validate([
            'expected_version' => ['required', 'integer', 'min:0'],
            'schema_version' => ['sometimes', 'integer', 'min:1', 'max:65535'],
            'payload' => ['required', 'array'],
            'effective_from' => ['nullable', 'date_format:Y-m-d'],
            'effective_to' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:effective_from'],
        ]);

        $payloadJson = json_encode($validated['payload'], JSON_THROW_ON_ERROR);
        if (strlen($payloadJson) > self::MAX_PAYLOAD_BYTES) {
            return response()->json(['error' => [
                'code' => 'configuration_payload_too_large',
                'message' => 'Configuration payload must not exceed 65536 bytes.',
            ]], 422);
        }

        $document = DB::table('configuration_documents')
            ->where('scope_type', $scopeType)
            ->where('scope_id', $scopeId)
            ->where('config_key', $configKey)
            ->lockForUpdate()
            ->first();

        $currentVersion = (int) ($document->version ?? 0);
        if ($currentVersion !== (int) $validated['expected_version']) {
            throw new ConflictHttpException('The configuration changed. Reload it before saving.');
        }

        $version = $currentVersion + 1;
        $schemaVersion = (int) ($validated['schema_version'] ?? $document->schema_version ?? 1);
        $effectiveFrom = $validated['effective_from'] ?? null;
        $effectiveTo = $validated['effective_to'] ?? null;
        $now = now();
        $actorId = $request->user()->id;
        $previousPayload = $document?->payload;

        if ($document === null) {
            $documentId = (string) Str::uuid();
            DB::table('configuration_documents')->insert([
                'id' => $documentId,
                'scope_type' => $scopeType,
                'scope_id' => $scopeId,
                'owner_user_id' => $organizationId === null ? $actorId : null,
                'organization_id' => $organizationId,
                'config_key' => $configKey,
                'schema_version' => $schemaVersion,
                'version' => $version,
                'payload' => $payloadJson,
                'effective_from' => $effectiveFrom,
                'effective_to' => $effectiveTo,
                'created_by_user_id' => $actorId,
                'updated_by_user_id' => $actorId,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        } else {
            $documentId = $document->id;
            DB::table('configuration_documents')->where('id', $documentId)->update([
                'schema_version' => $schemaVersion,
                'version' => $version,
                'payload' => $payloadJson,
                'effective_from' => $effectiveFrom,
                'effective_to' => $effectiveTo,
                'updated_by_user_id' => $actorId,
                'updated_at' => $now,
            ]);
        }

        DB::table('configuration_document_revisions')->insert([
            'id' => (string) Str::uuid(),
            'document_id' => $documentId,
            'version' => $version,
            'schema_version' => $schemaVersion,
            'payload' => $payloadJson,
            'previous_payload' => $previousPayload,
            'effective_from' => $effectiveFrom,
            'effective_to' => $effectiveTo,
            'actor_user_id' => $actorId,
            'created_at' => $now,
        ]);

        return $this->showDocument($scopeType, $scopeId, $configKey);
    }

    private function documentData(object $document): array
    {
        return [
            'id' => $document->id,
            'scope_type' => $document->scope_type,
            'scope_id' => $document->scope_id,
            'config_key' => $document->config_key,
            'schema_version' => (int) $document->schema_version,
            'version' => (int) $document->version,
            'payload' => json_decode($document->payload, true, 512, JSON_THROW_ON_ERROR),
            'effective_from' => $document->effective_from,
            'effective_to' => $document->effective_to,
            'created_by_user_id' => (string) $document->created_by_user_id,
            'updated_by_user_id' => (string) $document->updated_by_user_id,
            'created_at' => $document->created_at,
            'updated_at' => $document->updated_at,
        ];
    }

    private function lockOrganizationMembership(
        Request $request,
        string $organizationId,
        bool $forUpdate,
        bool $managerOnly,
    ): object {
        $organizationQuery = DB::table('organizations')->where('id', $organizationId);
        $forUpdate ? $organizationQuery->lockForUpdate() : $organizationQuery->sharedLock();
        $organizationQuery->first();

        $membershipQuery = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $request->user()->id)
            ->where('status', 'active');
        $forUpdate ? $membershipQuery->lockForUpdate() : $membershipQuery->sharedLock();
        $membership = $membershipQuery->first();

        abort_unless($membership !== null, 403, 'Active organization membership is required.');
        if ($managerOnly) {
            abort_unless(in_array($membership->role, ['owner', 'admin'], true), 403, 'Organization owner or admin role is required.');
        }

        return $membership;
    }
}
