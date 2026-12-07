<?php

namespace App\Http\Controllers\Api\V1;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class TimezoneController
{
    public function showPersonal(Request $request): JsonResponse
    {
        return response()->json(['data' => [
            'timezone' => $request->user()->timezone,
            'configured' => $request->user()->timezone !== null,
        ]]);
    }

    public function updatePersonal(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'timezone' => ['required', 'string', 'max:64', 'timezone'],
        ]);

        DB::table('users')->where('id', $request->user()->id)->update([
            'timezone' => $validated['timezone'],
            'updated_at' => now(),
        ]);

        return response()->json(['data' => [
            'timezone' => $validated['timezone'],
            'configured' => true,
        ]]);
    }

    public function showOrganizationRoster(Request $request, string $organizationId): JsonResponse
    {
        return DB::transaction(function () use ($request, $organizationId): JsonResponse {
            $this->lockMembership($request->user()->id, $organizationId, false);
            $organization = DB::table('organizations')
                ->where('id', $organizationId)
                ->first(['id', 'roster_timezone']);

            abort_unless($organization !== null, 404, 'Organization not found.');

            return response()->json(['data' => [
                'organization_id' => $organization->id,
                'roster_timezone' => $organization->roster_timezone,
                'configured' => $organization->roster_timezone !== null,
            ]]);
        });
    }

    public function updateOrganizationRoster(Request $request, string $organizationId): JsonResponse
    {
        $this->requireManager($request->user()->id, $organizationId);
        $validated = $request->validate([
            'roster_timezone' => ['required', 'string', 'max:64', 'timezone'],
        ]);

        return DB::transaction(function () use ($request, $organizationId, $validated): JsonResponse {
            $this->lockManager($request->user()->id, $organizationId, true);
            DB::table('organizations')->where('id', $organizationId)->update([
                'roster_timezone' => $validated['roster_timezone'],
                'updated_at' => now(),
            ]);

            return response()->json(['data' => [
                'organization_id' => $organizationId,
                'roster_timezone' => $validated['roster_timezone'],
                'configured' => true,
            ]]);
        });
    }

    private function lockMembership(int|string $userId, string $organizationId, bool $forUpdate): object
    {
        $organizationQuery = DB::table('organizations')->where('id', $organizationId);
        if ($forUpdate) {
            $organizationQuery->lockForUpdate();
        } else {
            $organizationQuery->sharedLock();
        }
        $organizationQuery->first();

        $membershipQuery = DB::table('organization_memberships')
            ->where('organization_id', $organizationId)
            ->where('user_id', $userId)
            ->where('status', 'active');
        if ($forUpdate) {
            $membershipQuery->lockForUpdate();
        } else {
            $membershipQuery->sharedLock();
        }
        $membership = $membershipQuery->first();

        abort_unless($membership !== null, 403, 'Active organization membership is required.');

        return $membership;
    }

    private function requireMembership(int|string $userId, string $organizationId): object
    {
        return $this->lockMembership($userId, $organizationId, false);
    }

    private function requireManager(int|string $userId, string $organizationId): object
    {
        $membership = $this->requireMembership($userId, $organizationId);
        abort_unless(
            in_array($membership->role, ['owner', 'admin'], true),
            403,
            'Organization owner or admin role is required.',
        );

        return $membership;
    }

    private function lockManager(int|string $userId, string $organizationId, bool $forUpdate): object
    {
        $membership = $this->lockMembership($userId, $organizationId, $forUpdate);
        abort_unless(
            in_array($membership->role, ['owner', 'admin'], true),
            403,
            'Organization owner or admin role is required.',
        );

        return $membership;
    }
}
