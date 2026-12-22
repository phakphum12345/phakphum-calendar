<?php

namespace Tests\Feature;

use Tests\TestCase;

class HealthApiTest extends TestCase
{

    public function test_liveness_returns_service_status_and_request_id(): void
    {
        $response = $this->withHeader('X-Request-ID', 'test-request-123')
            ->getJson('/api/v1/health');

        $response
            ->assertOk()
            ->assertHeader('X-Request-ID', 'test-request-123')
            ->assertJson([
                'status' => 'ok',
                'request_id' => 'test-request-123',
            ]);
    }

    public function test_invalid_request_id_is_replaced_with_a_generated_id(): void
    {
        $response = $this->withHeader('X-Request-ID', 'bad')
            ->getJson('/api/v1/health');

        $requestId = $response->headers->get('X-Request-ID');

        $response
            ->assertOk()
            ->assertJsonPath('request_id', $requestId);

        $this->assertNotSame('bad', $requestId);
        $this->assertMatchesRegularExpression('/^[0-9a-f-]{36}$/', (string) $requestId);
    }

    public function test_readiness_checks_the_database(): void
    {
        $this->getJson('/api/v1/ready')
            ->assertOk()
            ->assertJsonPath('status', 'ready')
            ->assertJsonPath('checks.database', 'ok');
    }

    public function test_readiness_reports_configured_optional_integrations_without_credentials(): void
    {
        config([
            'services.google.allowed_client_ids' => ['test-google-client.apps.googleusercontent.com'],
            'services.roster_analyzer.url' => 'http://roster-analyzer:8080',
            'services.roster_analyzer.token' => 'private-analyzer-token',
            'services.web_push.vapid_public_key' => 'public-vapid-key',
            'services.web_push.vapid_private_key' => 'private-vapid-key',
            'services.web_push.vapid_subject' => 'mailto:ops@example.test',
            'queue.default' => 'database',
        ]);

        $response = $this->getJson('/api/v1/ready');

        $response
            ->assertOk()
            ->assertJsonPath('capabilities.google_identity', 'configured')
            ->assertJsonPath('capabilities.roster_analysis', 'configured')
            ->assertJsonPath('capabilities.web_push', 'configured')
            ->assertJsonPath('capabilities.background_queue', 'configured');

        $this->assertStringNotContainsString('private-analyzer-token', $response->getContent());
        $this->assertStringNotContainsString('private-vapid-key', $response->getContent());
        $this->assertStringNotContainsString('public-vapid-key', $response->getContent());
    }

    public function test_readiness_marks_optional_integrations_as_unconfigured_without_blocking_core_api(): void
    {
        config([
            'services.google.allowed_client_ids' => [],
            'services.roster_analyzer.url' => null,
            'services.roster_analyzer.token' => null,
            'services.web_push.vapid_public_key' => null,
            'services.web_push.vapid_private_key' => null,
            'services.web_push.vapid_subject' => null,
            'queue.default' => 'sync',
        ]);

        $this->getJson('/api/v1/ready')
            ->assertOk()
            ->assertJsonPath('status', 'ready')
            ->assertJsonPath('checks.database', 'ok')
            ->assertJsonPath('capabilities.google_identity', 'not_configured')
            ->assertJsonPath('capabilities.roster_analysis', 'not_configured')
            ->assertJsonPath('capabilities.web_push', 'not_configured')
            ->assertJsonPath('capabilities.background_queue', 'inline');
    }

    public function test_readiness_treats_blank_google_client_ids_and_a_null_queue_as_unconfigured(): void
    {
        config([
            'services.google.allowed_client_ids' => [' ', ''],
            'services.roster_analyzer.url' => null,
            'services.roster_analyzer.token' => null,
            'services.web_push.vapid_public_key' => null,
            'services.web_push.vapid_private_key' => null,
            'services.web_push.vapid_subject' => null,
            'queue.default' => 'null',
        ]);

        $this->getJson('/api/v1/ready')
            ->assertOk()
            ->assertJsonPath('status', 'ready')
            ->assertJsonPath('capabilities.google_identity', 'not_configured')
            ->assertJsonPath('capabilities.background_queue', 'disabled');
    }

}
