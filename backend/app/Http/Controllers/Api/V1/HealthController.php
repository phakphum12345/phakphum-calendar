<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Throwable;

class HealthController extends Controller
{
    public function live(Request $request): JsonResponse
    {
        return response()->json([
            'status' => 'ok',
            'service' => config('app.name'),
            'request_id' => $request->attributes->get('request_id'),
        ]);
    }

    public function ready(Request $request): JsonResponse
    {
        try {
            DB::select('select 1');
        } catch (Throwable) {
            return response()->json([
                'status' => 'unavailable',
                'checks' => ['database' => 'failed'],
                'request_id' => $request->attributes->get('request_id'),
            ], 503);
        }

        return response()->json([
            'status' => 'ready',
            'checks' => ['database' => 'ok'],
            // These values describe configuration presence only. They do not
            // claim that external providers, workers or devices are reachable.
            'capabilities' => $this->capabilityConfiguration(),
            'request_id' => $request->attributes->get('request_id'),
        ]);
    }

    /**
     * Report optional integration configuration without exposing credentials.
     *
     * Keep optional capabilities separate from core readiness: a missing
     * analyzer or VAPID key must not make Schedule and configuration APIs
     * unavailable.
     *
     * @return array<string, string>
     */
    private function capabilityConfiguration(): array
    {
        $googleClientIds = config('services.google.allowed_client_ids', []);
        $googleIdentityConfigured = is_array($googleClientIds) && count(array_filter(
            $googleClientIds,
            static fn (mixed $clientId): bool => is_string($clientId) && trim($clientId) !== '',
        )) > 0;
        $analyzerUrl = trim((string) config('services.roster_analyzer.url', ''));
        $analyzerToken = trim((string) config('services.roster_analyzer.token', ''));
        $vapidPublicKey = trim((string) config('services.web_push.vapid_public_key', ''));
        $vapidPrivateKey = trim((string) config('services.web_push.vapid_private_key', ''));
        $vapidSubject = trim((string) config('services.web_push.vapid_subject', ''));
        $queueDriver = (string) config('queue.default', 'sync');

        return [
            'google_identity' => $googleIdentityConfigured
                ? 'configured'
                : 'not_configured',
            'roster_analysis' => $analyzerUrl !== '' && $analyzerToken !== ''
                ? 'configured'
                : 'not_configured',
            'web_push' => $vapidPublicKey !== '' && $vapidPrivateKey !== '' && $vapidSubject !== ''
                ? 'configured'
                : 'not_configured',
            'background_queue' => match ($queueDriver) {
                'sync' => 'inline',
                'null' => 'disabled',
                default => 'configured',
            },
        ];
    }
}
