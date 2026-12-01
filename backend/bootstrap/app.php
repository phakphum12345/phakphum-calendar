<?php

use App\Http\Middleware\AttachRequestId;
use App\Http\Middleware\AuthenticateGoogleAccount;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        // Backup payloads are integrity-protected canonical data; never normalize their contents.
        $middleware->trimStrings(except: [
            fn (Request $request): bool => $request->is('api/v1/documentation/backup/*'),
        ]);
        $middleware->convertEmptyStringsToNull(except: [
            fn (Request $request): bool => $request->is('api/v1/documentation/backup/*'),
        ]);
        $middleware->api(prepend: [
            AttachRequestId::class,
        ]);
        $middleware->alias([
            'google.account' => AuthenticateGoogleAccount::class,
        ]);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*'),
        );
        $exceptions->respond(function (Response $response): Response {
            $request = request();
            if (! $request->is('api/*') || $response->getStatusCode() < 400) {
                return $response;
            }

            $requestId = $request->attributes->get('request_id');
            if (! is_string($requestId) || $requestId === '') {
                return $response;
            }

            $response->headers->set('X-Request-ID', $requestId);
            if (! str_contains(
                strtolower($response->headers->get('Content-Type', '')),
                'application/json',
            )) {
                return $response;
            }

            $payload = json_decode((string) $response->getContent(), true);
            if (! is_array($payload)) {
                return $response;
            }

            $payload['request_id'] = $requestId;
            $response->setContent(json_encode(
                $payload,
                JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR,
            ));

            return $response;
        });
    })->create();
