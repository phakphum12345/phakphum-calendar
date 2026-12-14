<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class RosterAnalysisApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'alice-token' => [
                'sub' => 'google-alice',
                'email' => 'alice@example.com',
                'email_verified' => true,
                'name' => 'Alice',
            ],
        ]));

        config([
            'services.roster_analyzer.url' => 'http://roster-analyzer:8080',
            'services.roster_analyzer.token' => 'private-service-token',
            'services.roster_analyzer.timeout' => 45,
        ]);
    }

    public function test_authenticated_workbook_inspection_is_forwarded_to_private_service(): void
    {
        Http::fake([
            'http://roster-analyzer:8080/internal/v1/inspect/workbook' => Http::response([
                'schema_version' => '1.0',
                'source' => ['kind' => 'workbook', 'sha256' => str_repeat('a', 64)],
                'workbook' => ['sheet_count' => 1, 'sheets' => []],
            ]),
        ]);

        $response = $this->withHeader('X-Request-ID', 'roster-inspect-123')
            ->post('/api/v1/roster-analysis/workbooks', [
                'upload' => UploadedFile::fake()->createWithContent('roster.xlsx', 'source bytes'),
            ], ['Authorization' => 'Bearer alice-token']);

        $response->assertOk()
            ->assertHeader('X-Request-ID', 'roster-inspect-123')
            ->assertJsonPath('schema_version', '1.0')
            ->assertJsonPath('source.kind', 'workbook')
            ->assertJsonPath('request_id', 'roster-inspect-123');

        Http::assertSent(static function ($request): bool {
            return $request->url() === 'http://roster-analyzer:8080/internal/v1/inspect/workbook'
                && $request->hasHeader('Authorization', 'Bearer private-service-token');
        });
    }

    public function test_authenticated_image_inspection_uses_the_image_endpoint(): void
    {
        Http::fake([
            'http://roster-analyzer:8080/internal/v1/inspect/image' => Http::response([
                'schema_version' => '1.0',
                'source' => ['kind' => 'image', 'sha256' => str_repeat('b', 64)],
                'ocr' => ['text' => 'เวร เช้า', 'tokens' => []],
            ]),
        ]);

        $this->post('/api/v1/roster-analysis/images', [
            'upload' => UploadedFile::fake()->createWithContent('roster.png', 'image bytes'),
        ], ['Authorization' => 'Bearer alice-token'])
            ->assertOk()
            ->assertJsonPath('source.kind', 'image')
            ->assertJsonPath('ocr.text', 'เวร เช้า');

        Http::assertSent(static fn ($request): bool => str_ends_with(
            $request->url(),
            '/internal/v1/inspect/image',
        ));
    }

    public function test_roster_inspection_requires_google_authentication(): void
    {
        Http::fake();

        $this->post('/api/v1/roster-analysis/workbooks', [
            'upload' => UploadedFile::fake()->createWithContent('roster.xlsx', 'source bytes'),
        ])->assertUnauthorized();

        Http::assertNothingSent();
    }

    public function test_roster_inspection_fails_closed_when_private_service_is_not_configured(): void
    {
        config([
            'services.roster_analyzer.url' => '',
            'services.roster_analyzer.token' => '',
        ]);
        Http::fake();

        $this->post('/api/v1/roster-analysis/workbooks', [
            'upload' => UploadedFile::fake()->createWithContent('roster.xlsx', 'source bytes'),
        ], ['Authorization' => 'Bearer alice-token'])
            ->assertServiceUnavailable()
            ->assertJsonPath('error.code', 'roster_analyzer_unavailable');

        Http::assertNothingSent();
    }

    public function test_invalid_source_extension_is_rejected_before_forwarding(): void
    {
        Http::fake();

        $this->post('/api/v1/roster-analysis/workbooks', [
            'upload' => UploadedFile::fake()->createWithContent('roster.csv', 'a,b'),
        ], ['Authorization' => 'Bearer alice-token'])
            ->assertUnprocessable();

        Http::assertNothingSent();
    }

    public function test_private_service_failures_are_sanitized_for_the_client(): void
    {
        Http::fake([
            'http://roster-analyzer:8080/internal/v1/inspect/workbook' => Http::response([
                'detail' => 'internal network and stack detail',
            ], 503),
        ]);

        $response = $this->post('/api/v1/roster-analysis/workbooks', [
            'upload' => UploadedFile::fake()->createWithContent('roster.xlsx', 'source bytes'),
        ], ['Authorization' => 'Bearer alice-token'])
            ->assertBadGateway()
            ->assertJsonPath('error.code', 'roster_analysis_failed');

        $this->assertStringNotContainsString('internal network', $response->getContent());
    }
}
