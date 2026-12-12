<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class NotificationPreferencesApiTest extends TestCase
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

    public function test_preferences_return_safe_defaults_and_are_scoped_to_the_signed_in_user(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();
        $this->getJson('/api/v1/me', $this->auth('other-token'))->assertOk();

        $defaults = $this->getJson(
            '/api/v1/notifications/preferences',
            $this->auth('owner-token'),
        );
        $defaults->assertOk()
            ->assertJsonCount(3, 'data')
            ->assertJsonPath('data.0.category', 'shift_transactions')
            ->assertJsonPath('data.0.enabled', true)
            ->assertJsonPath('data.1.category', 'calendar_sync')
            ->assertJsonPath('data.1.enabled', true)
            ->assertJsonPath('data.2.category', 'system_updates')
            ->assertJsonPath('data.2.enabled', false);

        $this->putJson(
            '/api/v1/notifications/preferences',
            ['preferences' => ['shift_transactions' => false, 'calendar_sync' => false]],
            $this->auth('owner-token'),
        )->assertOk()
            ->assertJsonPath('data.0.enabled', false)
            ->assertJsonPath('data.1.enabled', false);

        $this->getJson(
            '/api/v1/notifications/preferences',
            $this->auth('other-token'),
        )->assertOk()
            ->assertJsonPath('data.0.enabled', true)
            ->assertJsonPath('data.1.enabled', true);
    }

    public function test_preferences_reject_unknown_categories(): void
    {
        $this->getJson('/api/v1/me', $this->auth('owner-token'))->assertOk();

        $this->putJson(
            '/api/v1/notifications/preferences',
            ['preferences' => ['unknown_category' => false]],
            $this->auth('owner-token'),
        )->assertUnprocessable();
    }

    public function test_preferences_require_authentication(): void
    {
        $this->getJson('/api/v1/notifications/preferences')->assertUnauthorized();
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }
}
