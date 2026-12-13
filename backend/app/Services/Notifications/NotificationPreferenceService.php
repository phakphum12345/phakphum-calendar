<?php

namespace App\Services\Notifications;

use Illuminate\Support\Facades\DB;

final class NotificationPreferenceService
{
    private const DEFINITIONS = [
        'shift_transactions' => [
            'label' => 'Shift transaction updates',
            'description' => 'Give-up, receive, exchange, approval and fulfillment updates.',
            'default_enabled' => true,
        ],
        'calendar_sync' => [
            'label' => 'Calendar sync updates',
            'description' => 'Results and failures from Google Calendar synchronization.',
            'default_enabled' => true,
        ],
        'system_updates' => [
            'label' => 'System updates',
            'description' => 'Important service and account announcements.',
            'default_enabled' => false,
        ],
    ];

    public static function definitions(): array
    {
        return self::DEFINITIONS;
    }

    public function listForUser(int $userId): array
    {
        $saved = DB::table('notification_preferences')
            ->where('user_id', $userId)
            ->pluck('enabled', 'category');
        $items = [];

        foreach (self::DEFINITIONS as $category => $definition) {
            $items[] = [
                'category' => $category,
                'label' => $definition['label'],
                'description' => $definition['description'],
                'enabled' => $saved->has($category)
                    ? (bool) $saved->get($category)
                    : $definition['default_enabled'],
                'default_enabled' => $definition['default_enabled'],
            ];
        }

        return $items;
    }

    public function updateForUser(int $userId, array $preferences): array
    {
        $now = now();

        foreach ($preferences as $category => $enabled) {
            $query = DB::table('notification_preferences')
                ->where('user_id', $userId)
                ->where('category', $category);

            if ($query->exists()) {
                $query->update([
                    'enabled' => (bool) $enabled,
                    'updated_at' => $now,
                ]);
            } else {
                DB::table('notification_preferences')->insert([
                    'user_id' => $userId,
                    'category' => $category,
                    'enabled' => (bool) $enabled,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }
        }

        return $this->listForUser($userId);
    }

    public function isEnabled(int $userId, string $notificationType): bool
    {
        $category = $this->categoryForType($notificationType);
        if ($category === null) {
            return false;
        }

        $saved = DB::table('notification_preferences')
            ->where('user_id', $userId)
            ->where('category', $category)
            ->value('enabled');

        return $saved === null
            ? self::DEFINITIONS[$category]['default_enabled']
            : (bool) $saved;
    }

    private function categoryForType(string $notificationType): ?string
    {
        return match (true) {
            str_starts_with($notificationType, 'shift.transaction.') => 'shift_transactions',
            str_starts_with($notificationType, 'calendar.sync.') => 'calendar_sync',
            str_starts_with($notificationType, 'system.') => 'system_updates',
            default => null,
        };
    }
}
