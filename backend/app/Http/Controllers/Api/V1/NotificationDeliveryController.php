<?php

namespace App\Http\Controllers\Api\V1;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

final class NotificationDeliveryController
{
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'limit' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);
        $limit = (int) ($validated['limit'] ?? 20);

        $records = DB::table('notification_outbox')
            ->where('user_id', $request->user()->id)
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->paginate($limit, [
                'id',
                'notification_type',
                'payload',
                'status',
                'attempts',
                'sent_at',
                'last_error',
                'created_at',
            ]);

        $outboxIds = $records->getCollection()
            ->pluck('id')
            ->map(static fn ($id): int => (int) $id)
            ->all();
        $deliverySummary = [];

        if ($outboxIds !== []) {
            $deliveries = DB::table('notification_deliveries')
                ->whereIn('outbox_id', $outboxIds)
                ->get(['outbox_id', 'status']);

            foreach ($deliveries as $delivery) {
                $outboxId = (int) $delivery->outbox_id;
                $deliverySummary[$outboxId] ??= [
                    'total' => 0,
                    'sent' => 0,
                    'pending' => 0,
                    'processing' => 0,
                    'failed' => 0,
                    'expired' => 0,
                    'other' => 0,
                ];
                $deliverySummary[$outboxId]['total']++;
                $status = (string) $delivery->status;
                $bucket = array_key_exists($status, $deliverySummary[$outboxId])
                    ? $status
                    : 'other';
                if ($bucket !== 'total') {
                    $deliverySummary[$outboxId][$bucket]++;
                }
            }
        }

        $items = $records->getCollection()->map(function (object $record) use ($deliverySummary): array {
            $decoded = json_decode((string) $record->payload, true);
            $payload = is_array($decoded) ? $decoded : [];
            $lastError = is_string($record->last_error)
                && preg_match('/^[A-Za-z0-9._-]{1,96}$/D', $record->last_error) === 1
                ? $record->last_error
                : null;

            return [
                'id' => (int) $record->id,
                'type' => (string) $record->notification_type,
                'title' => $this->safeText($payload['title'] ?? null, 120)
                    ?? (string) $record->notification_type,
                'body' => $this->safeText($payload['body'] ?? null, 280),
                'status' => (string) $record->status,
                'attempts' => (int) $record->attempts,
                'created_at' => (string) $record->created_at,
                'sent_at' => $record->sent_at === null ? null : (string) $record->sent_at,
                'last_error_code' => $lastError,
                'delivery_summary' => $deliverySummary[(int) $record->id] ?? [
                    'total' => 0,
                    'sent' => 0,
                    'pending' => 0,
                    'processing' => 0,
                    'failed' => 0,
                    'expired' => 0,
                    'other' => 0,
                ],
            ];
        });

        return response()->json([
            'data' => $items->values(),
            'meta' => [
                'current_page' => $records->currentPage(),
                'has_more' => $records->hasMorePages(),
                'per_page' => $records->perPage(),
                'total' => $records->total(),
            ],
        ]);
    }

    private function safeText(mixed $value, int $maxLength): ?string
    {
        if (! is_string($value)) {
            return null;
        }

        $text = trim($value);

        return $text === '' ? null : mb_substr($text, 0, $maxLength);
    }
}
