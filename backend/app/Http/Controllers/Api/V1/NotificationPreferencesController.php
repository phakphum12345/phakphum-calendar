<?php

namespace App\Http\Controllers\Api\V1;

use App\Services\Notifications\NotificationPreferenceService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

final class NotificationPreferencesController
{
    public function index(
        Request $request,
        NotificationPreferenceService $preferences,
    ): JsonResponse {
        return response()->json([
            'data' => $preferences->listForUser((int) $request->user()->id),
        ]);
    }

    public function update(
        Request $request,
        NotificationPreferenceService $preferences,
    ): JsonResponse {
        $validated = $request->validate([
            'preferences' => ['required', 'array', 'min:1'],
            'preferences.*' => ['required', 'boolean'],
        ]);
        $unknown = array_diff(
            array_keys($validated['preferences']),
            array_keys(NotificationPreferenceService::definitions()),
        );
        if ($unknown !== []) {
            throw ValidationException::withMessages([
                'preferences' => 'Unknown notification preference category.',
            ]);
        }

        return response()->json([
            'data' => $preferences->updateForUser(
                (int) $request->user()->id,
                $validated['preferences'],
            ),
        ]);
    }
}
