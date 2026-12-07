<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Route;
use Tests\TestCase;

class ClientErrorApiTest extends TestCase
{
    public function test_valid_client_error_is_accepted_with_correlation_id(): void
    {
        $response = $this->withHeader('X-Request-ID', 'diagnostic-request-123')
            ->postJson('/api/v1/diagnostics/client-errors', [
                'error_code' => 'calendar.sync.failed',
                'category' => 'calendar',
                'message' => 'Provider returned a temporary failure.',
                'platform' => 'android',
                'app_version' => '4.1.0',
                'occurred_at' => '2026-07-26T10:00:00+07:00',
            ]);

        $response
            ->assertAccepted()
            ->assertHeader('X-Request-ID', 'diagnostic-request-123')
            ->assertJson([
                'status' => 'accepted',
                'request_id' => 'diagnostic-request-123',
            ]);
    }

    public function test_client_message_content_is_not_written_to_server_logs(): void
    {
        $message = 'Authorization: Bearer secret-token user@example.com';
        Log::shouldReceive('warning')
            ->once()
            ->with('Shift Tools client error', \Mockery::on(
                static function (array $context) use ($message): bool {
                    $encoded = json_encode($context);

                    return ! array_key_exists('message', $context)
                        && $context['message_length'] === mb_strlen($message)
                        && ! str_contains((string) $encoded, 'secret-token')
                        && ! str_contains((string) $encoded, 'user@example.com');
                },
            ));

        $this->postJson('/api/v1/diagnostics/client-errors', [
            'error_code' => 'calendar.sync.failed',
            'category' => 'calendar',
            'message' => $message,
            'platform' => 'android',
            'app_version' => '4.1.0',
            'occurred_at' => '2026-07-26T10:00:00+07:00',
        ])->assertAccepted();
    }

    public function test_validation_error_body_includes_the_response_correlation_id(): void
    {
        $requestId = 'validation-request-123';

        $response = $this->withHeader('X-Request-ID', $requestId)
            ->postJson('/api/v1/diagnostics/client-errors', [
                'error_code' => 'invalid code with spaces',
                'category' => 'calendar',
                'message' => 'Failure',
                'platform' => 'android',
                'app_version' => '4.1.0',
                'occurred_at' => 'not-a-date',
            ])
            ->assertUnprocessable()
            ->assertHeader('X-Request-ID', $requestId)
            ->assertJsonPath('request_id', $requestId)
            ->assertJsonPath('error.code', 'validation_failed');

        $this->assertEqualsCanonicalizing(
            ['error_code', 'occurred_at'],
            $response->json('error.details.fields'),
        );
    }

    public function test_manual_authentication_errors_use_the_shared_error_envelope(): void
    {
        $requestId = 'unauthenticated-request-123';

        $this->withHeader('X-Request-ID', $requestId)
            ->getJson('/api/v1/me')
            ->assertUnauthorized()
            ->assertHeader('X-Request-ID', $requestId)
            ->assertJsonPath('error.code', 'unauthenticated')
            ->assertJsonPath('request_id', $requestId);
    }

    public function test_unknown_api_routes_use_a_stable_not_found_error_code(): void
    {
        $requestId = 'not-found-request-123';

        $this->withHeader('X-Request-ID', $requestId)
            ->getJson('/api/v1/route-that-does-not-exist')
            ->assertNotFound()
            ->assertHeader('X-Request-ID', $requestId)
            ->assertJsonPath('request_id', $requestId)
            ->assertJsonPath('error.code', 'not_found')
            ->assertJsonPath('error.message', 'The requested resource was not found.');
    }

    public function test_error_details_are_allowlisted_and_bounded(): void
    {
        Route::middleware('api')->get('/api/v1/testing/conflict', static function () {
            return response()->json([
                'error' => [
                    'code' => 'revision_conflict',
                    'message' => 'The document changed.',
                    'details' => [
                        'current_revision' => str_repeat('r', 200),
                        'access_token' => 'must-not-leak',
                        'fields' => array_fill(0, 60, 'field_name'),
                    ],
                ],
            ], 409);
        });

        $response = $this->getJson('/api/v1/testing/conflict')
            ->assertConflict()
            ->assertJsonPath('error.code', 'revision_conflict');

        $details = $response->json('error.details');
        $this->assertSame(128, mb_strlen($details['current_revision']));
        $this->assertArrayNotHasKey('access_token', $details);
        $this->assertCount(50, $details['fields']);
        $this->assertNotEmpty($response->json('request_id'));
        $this->assertSame(
            $response->json('request_id'),
            $response->headers->get('X-Request-ID'),
        );
    }

    public function test_server_errors_do_not_expose_exception_details(): void
    {
        Route::get('/api/v1/testing/server-error', static function () {
            throw new \RuntimeException('sensitive internal detail');
        });

        $response = $this->withHeader('X-Request-ID', 'server-error-request-123')
            ->getJson('/api/v1/testing/server-error')
            ->assertInternalServerError()
            ->assertJsonPath('error.code', 'internal_error')
            ->assertJsonPath('error.message', 'An unexpected server error occurred.')
            ->assertJsonPath('request_id', 'server-error-request-123');

        $this->assertStringNotContainsString('sensitive internal detail', $response->getContent());
        $this->assertArrayNotHasKey('trace', $response->json());
    }

    public function test_server_error_payload_is_reduced_to_the_safe_envelope(): void
    {
        Route::middleware('api')->get('/api/v1/testing/server-error-payload', static function () {
            return response()->json([
                'message' => 'sensitive top-level message',
                'debug_context' => ['access_token' => 'must-not-leak'],
                'error' => [
                    'code' => 'provider_internal_failure',
                    'message' => 'sensitive nested message',
                    'details' => ['access_token' => 'must-not-leak'],
                    'trace' => 'sensitive stack trace',
                ],
            ], 500);
        });

        $response = $this->withHeader('X-Request-ID', 'server-payload-request-123')
            ->getJson('/api/v1/testing/server-error-payload')
            ->assertInternalServerError()
            ->assertJsonPath('error.code', 'provider_internal_failure')
            ->assertJsonPath('error.message', 'An unexpected server error occurred.')
            ->assertJsonPath('request_id', 'server-payload-request-123');

        $this->assertSame([
            'request_id' => 'server-payload-request-123',
            'message' => 'An unexpected server error occurred.',
            'error' => [
                'code' => 'provider_internal_failure',
                'message' => 'An unexpected server error occurred.',
            ],
        ], $response->json());
    }

    public function test_missing_and_invalid_request_ids_are_generated_and_echoed_in_error_bodies(): void
    {
        $responses = [
            $this->getJson('/api/v1/route-that-does-not-exist'),
            $this->withHeader('X-Request-ID', 'invalid request id')
                ->getJson('/api/v1/route-that-does-not-exist'),
            $this->withHeader('X-Request-ID', str_repeat('x', 129))
                ->getJson('/api/v1/route-that-does-not-exist'),
        ];

        foreach ($responses as $response) {
            $response->assertNotFound();
            $requestId = $response->headers->get('X-Request-ID');
            $this->assertIsString($requestId);
            $this->assertMatchesRegularExpression('/^[A-Za-z0-9._-]{8,128}$/', $requestId);
            $this->assertSame($requestId, $response->json('request_id'));
        }
    }

    public function test_error_status_matrix_preserves_safe_codes_messages_and_retry_after(): void
    {
        Route::middleware('api')->get(
            '/api/v1/testing/error-status/{status}',
            static function (string $status) {
                return response()->json([
                    'message' => 'A request-specific diagnostic message.',
                ], intval($status))->header('Retry-After', '17');
            },
        );

        $cases = [
            400 => ['invalid_request', 'The request is invalid.'],
            403 => ['forbidden', 'You are not authorized to perform this action.'],
            412 => ['precondition_failed', 'The request precondition failed.'],
            429 => ['rate_limited', 'Too many requests. Please try again later.'],
            503 => ['internal_error', 'An unexpected server error occurred.'],
        ];

        foreach ($cases as $status => [$code, $message]) {
            $requestId = 'error-status-'.$status.'-request';
            $response = $this->withHeader('X-Request-ID', $requestId)
                ->getJson('/api/v1/testing/error-status/'.$status);

            $response->assertStatus($status)
                ->assertHeader('X-Request-ID', $requestId)
                ->assertHeader('Retry-After', '17')
                ->assertJsonPath('request_id', $requestId)
                ->assertJsonPath('error.code', $code)
                ->assertJsonPath('error.message', $message);
        }
    }

    public function test_sensitive_or_unstructured_fields_are_rejected(): void
    {
        $this->postJson('/api/v1/diagnostics/client-errors', [
            'error_code' => 'invalid code with spaces',
            'category' => 'calendar',
            'message' => 'Failure',
            'platform' => 'android',
            'app_version' => '4.1.0',
            'occurred_at' => 'not-a-date',
            'access_token' => 'must-not-be-accepted',
        ])->assertUnprocessable()
            ->assertJsonValidationErrors(['error_code', 'occurred_at', 'access_token']);
    }
}
