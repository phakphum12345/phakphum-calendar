<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Route;
use Tests\TestCase;

class ProtectedApiRouteAcceptanceTest extends TestCase
{
    use RefreshDatabase;

    public function test_every_protected_v1_route_rejects_anonymous_requests_with_a_correlated_error(): void
    {
        $publicRoutes = [
            'api/v1/health',
            'api/v1/ready',
            'api/v1/diagnostics/client-errors',
        ];

        $protectedRoutes = collect(Route::getRoutes())
            ->filter(static function ($route) use ($publicRoutes): bool {
                return str_starts_with($route->uri(), 'api/v1/')
                    && in_array($route->uri(), $publicRoutes, true) === false;
            })
            ->values();

        $this->assertNotEmpty($protectedRoutes, 'The protected API route inventory must not be empty.');

        foreach ($protectedRoutes as $index => $route) {
            $method = collect($route->methods())
                ->first(static fn (string $candidate): bool => in_array(
                    $candidate,
                    ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
                    true,
                ));

            $this->assertNotNull($method, 'Every protected API route must expose a testable HTTP method.');

            $uri = preg_replace_callback(
                '/\{([^}?]+)\??\}/',
                static function (array $matches): string {
                    $parameter = strtolower($matches[1]);

                    return match ($parameter) {
                        'userid', 'requestid' => '999999',
                        'workflowtype' => 'give_up',
                        'scheduleid' => 'e2e-auth-scope',
                        'operationkey' => 'e2e-operation',
                        default => '00000000-0000-4000-8000-000000000001',
                    };
                },
                $route->uri(),
            );

            $requestId = sprintf('sec01-route-%04d', $index + 1);
            $response = $this->call(
                $method,
                '/'.$uri,
                [],
                [],
                [],
                [
                    'HTTP_ACCEPT' => 'application/json',
                    'HTTP_X_REQUEST_ID' => $requestId,
                ],
            );

            $routeName = $route->getName() ?? $route->uri();
            $this->assertSame(
                401,
                $response->getStatusCode(),
                sprintf('Anonymous access must be denied for %s %s.', $method, $routeName),
            );
            $response->assertHeader('X-Request-ID', $requestId)
                ->assertJsonPath('request_id', $requestId)
                ->assertJsonPath('error.code', 'unauthenticated');
        }
    }
}
