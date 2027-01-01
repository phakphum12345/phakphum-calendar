<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class NotificationDeliveryApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'app.key' => 'base64:'.base64_encode(str_repeat('a', 32)),
        ]);

        $this->app->instance(
            GoogleIdentityTokenVerifier::class,
            new FakeGoogleIdentityTokenVerifier([
                'owner-token' => [
                    'sub' => 'google-owner',
                    'email' => 'owner@example.com',
                    'email_verified' => true,
                    'name' => 'Owner',
                ],
                'other-token' => [
                    'sub' => 'google-other',
                    'email' => 'other@example.com',
                    'email_verified' => true,
                    'name' => 'Other',
                ],
            ]),
        );
    }

    public function test_user_sees_only_their_notification_history_and_safe_delivery_summary(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('other-token'))->assertOk();

        $ownerId = (int) DB::table('users')
            ->where('email', 'owner@example.com')
            ->value('id');
        $otherId = (int) DB::table('users')
            ->where('email', 'other@example.com')
            ->value('id');
        $subscriptionId = $this->registerSubscription('owner-token', 'owner-device');

        $now = now();
        $ownerOutboxId = $this->insertOutbox($ownerId, 'owner-key', [
            'title' => 'Shift transaction approved',
            'body' => 'Your shift transfer was approved.',
            'url' => 'https://app.example.test/private/path',
            'tag' => 'shift-transaction-1',
        ], $now);
        $this->insertOutbox($otherId, 'other-key', [
            'title' => 'Other account notification',
            'body' => 'Must not be visible to owner.',
        ], $now);

        DB::table('notification_deliveries')->insert([
            'outbox_id' => $ownerOutboxId,
            'subscription_id' => $subscriptionId,
            'status' => 'sent',
            'attempts' => 1,
            'sent_at' => $now,
            'created_at' => $now,
            'updated_at' => $now,
        ]);

        $response = $this->getJson(
            '/api/v1/notifications/deliveries?limit=10',
            $this->auth('owner-token'),
        );

        $response->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $ownerOutboxId)
            ->assertJsonPath('data.0.title', 'Shift transaction approved')
            ->assertJsonPath('data.0.body', 'Your shift transfer was approved.')
            ->assertJsonPath('data.0.status', 'sent')
            ->assertJsonPath('data.0.delivery_summary.total', 1)
            ->assertJsonPath('data.0.delivery_summary.sent', 1)
            ->assertJsonPath('meta.has_more', false)
            ->assertJsonMissingPath('data.0.url')
            ->assertJsonMissingPath('data.0.payload')
            ->assertJsonMissingPath('data.0.subscription_id')
            ->assertJsonMissingPath('data.0.user_id');

        $this->assertStringNotContainsString(
            'app.example.test/private/path',
            $response->getContent(),
        );
        $this->assertStringNotContainsString('owner-device', $response->getContent());
    }

    public function test_notification_history_paginates_same_timestamp_rows_without_leaking_other_users(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('other-token'))->assertOk();

        $ownerId = (int) DB::table('users')
            ->where('email', 'owner@example.com')
            ->value('id');
        $otherId = (int) DB::table('users')
            ->where('email', 'other@example.com')
            ->value('id');
        $now = now();

        $firstId = $this->insertOutbox($ownerId, 'page-owner-1', ['title' => 'First'], $now);
        $secondId = $this->insertOutbox($ownerId, 'page-owner-2', ['title' => 'Second'], $now);
        $thirdId = $this->insertOutbox($ownerId, 'page-owner-3', ['title' => 'Third'], $now);
        $this->insertOutbox($otherId, 'page-other', ['title' => 'Private other user row'], $now);

        $firstPage = $this->getJson(
            '/api/v1/notifications/deliveries?limit=2&page=1',
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('meta.current_page', 1)
            ->assertJsonPath('meta.has_more', true);

        $secondPage = $this->getJson(
            '/api/v1/notifications/deliveries?limit=2&page=2',
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('meta.current_page', 2)
            ->assertJsonPath('meta.has_more', false);

        $firstPageIds = collect($firstPage->json('data'))->pluck('id')->all();
        $secondPageIds = collect($secondPage->json('data'))->pluck('id')->all();

        $this->assertSame([$thirdId, $secondId], $firstPageIds);
        $this->assertSame([$firstId], $secondPageIds);
        $this->assertSame([], array_values(array_intersect($firstPageIds, $secondPageIds)));
        $this->assertStringNotContainsString('Private other user row', $firstPage->getContent());
        $this->assertStringNotContainsString('Private other user row', $secondPage->getContent());
    }

    public function test_notification_history_requires_authentication(): void
    {
        $this->getJson('/api/v1/notifications/deliveries')->assertUnauthorized();
    }

    public function test_notification_history_rejects_invalid_page_size(): void
    {
        $this->getJson(
            '/api/v1/notifications/deliveries?limit=1000',
            $this->auth('owner-token'),
        )->assertUnprocessable();
    }

    private function registerSubscription(string $token, string $device): int
    {
        $endpoint = "https://fcm.googleapis.com/fcm/send/{$device}";
        $p256dh = rtrim(strtr(base64_encode("\x04".str_repeat("\x01", 64)), '+/', '-_'), '=');
        $auth = rtrim(strtr(base64_encode(str_repeat("\x02", 16)), '+/', '-_'), '=');

        $this->postJson('/api/v1/push-subscriptions', [
            'endpoint' => $endpoint,
            'keys' => [
                'p256dh' => $p256dh,
                'auth' => $auth,
            ],
        ], $this->auth($token))->assertCreated();

        return (int) DB::table('web_push_subscriptions')
            ->where('endpoint_hash', hash('sha256', $endpoint))
            ->value('id');
    }

    private function insertOutbox(
        int $userId,
        string $idempotencyKey,
        array $payload,
        mixed $now,
    ): int {
        return (int) DB::table('notification_outbox')->insertGetId([
            'user_id' => $userId,
            'notification_type' => 'shift.transaction.approved',
            'idempotency_key' => $idempotencyKey,
            'payload' => json_encode($payload, JSON_THROW_ON_ERROR),
            'status' => 'sent',
            'attempts' => 1,
            'available_at' => $now,
            'sent_at' => $now,
            'created_at' => $now,
            'updated_at' => $now,
        ]);
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
