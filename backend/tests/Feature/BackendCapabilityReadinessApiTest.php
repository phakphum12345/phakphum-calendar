<?php

namespace Tests\Feature;

use Tests\TestCase;

class BackendCapabilityReadinessApiTest extends TestCase
{
    public function test_readiness_reports_optional_integration_configuration_without_secrets(): void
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

        $configured = $this->getJson('/api/v1/ready');

        $configured
            ->assertOk()
            ->assertJsonPath('status', 'ready')
            ->assertJsonPath('checks.database', 'ok')
            ->assertJsonPath('capabilities.google_identity', 'configured')
            ->assertJsonPath('capabilities.roster_analysis', 'configured')
            ->assertJsonPath('capabilities.web_push', 'configured')
            ->assertJsonPath('capabilities.background_queue', 'configured');

        $this->assertStringNotContainsString('private-analyzer-token', $configured->getContent());
        $this->assertStringNotContainsString('private-vapid-key', $configured->getContent());
        $this->assertStringNotContainsString('public-vapid-key', $configured->getContent());

        config([
            'services.google.allowed_client_ids' => [' ', ''],
            'services.roster_analyzer.url' => null,
            'services.roster_analyzer.token' => null,
            'services.web_push.vapid_public_key' => null,
            'services.web_push.vapid_private_key' => null,
            'services.web_push.vapid_subject' => null,
            'queue.default' => 'sync',
        ]);

        $inline = $this->getJson('/api/v1/ready');

        $inline
            ->assertOk()
            ->assertJsonPath('status', 'ready')
            ->assertJsonPath('capabilities.google_identity', 'not_configured')
            ->assertJsonPath('capabilities.roster_analysis', 'not_configured')
            ->assertJsonPath('capabilities.web_push', 'not_configured')
            ->assertJsonPath('capabilities.background_queue', 'inline');

        config(['queue.default' => 'null']);

        $this->getJson('/api/v1/ready')
            ->assertOk()
            ->assertJsonPath('capabilities.background_queue', 'disabled');

        config([
            'services.roster_analyzer.url' => 'http://roster-analyzer:8080',
            'services.roster_analyzer.token' => ' ',
            'queue.default' => 'failover',
        ]);

        $partial = $this->getJson('/api/v1/ready');

        $partial
            ->assertOk()
            ->assertJsonPath('capabilities.roster_analysis', 'not_configured')
            ->assertJsonPath('capabilities.background_queue', 'configured');
    }
}
