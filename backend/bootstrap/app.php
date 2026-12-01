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
            return AttachRequestId::normalizeApiError(request(), $response);
        });
    })->create();
