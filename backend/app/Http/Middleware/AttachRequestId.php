<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\Response;

class AttachRequestId
{
    public function handle(Request $request, Closure $next): Response
    {
        $requestId = $request->header('X-Request-ID');
        if (is_string($requestId) === false || preg_match('/^[A-Za-z0-9._-]{8,128}$/', $requestId) !== 1) {
            $requestId = (string) Str::uuid();
        }

        $request->attributes->set('request_id', $requestId);
        $response = $next($request);

        return self::normalizeApiError($request, $response);
    }

    public static function normalizeApiError(Request $request, Response $response): Response
    {
        if ($request->is('api/*') === false) {
            return $response;
        }

        $requestId = $request->attributes->get('request_id');
        if (is_string($requestId) === false || preg_match('/^[A-Za-z0-9._-]{8,128}$/', $requestId) !== 1) {
            $requestId = $request->header('X-Request-ID');
            if (is_string($requestId) === false || preg_match('/^[A-Za-z0-9._-]{8,128}$/', $requestId) !== 1) {
                $requestId = (string) Str::uuid();
            }
            $request->attributes->set('request_id', $requestId);
        }
        $response->headers->set('X-Request-ID', $requestId);

        if ($response->getStatusCode() < 400 || is_string($requestId) === false || $requestId === '' ||
            str_contains(
                strtolower($response->headers->get('Content-Type', '')),
                'application/json',
            ) === false) {
            return $response;
        }

        $payload = json_decode((string) $response->getContent(), true);
        if (is_array($payload) === false) {
            return $response;
        }

        $status = $response->getStatusCode();
        $sourceError = is_array($payload['error'] ?? null) ? $payload['error'] : [];
        $code = $status >= 500 ? 'internal_error' : ($sourceError['code'] ?? null);
        if (
            is_string($code) === false ||
            preg_match('/^[a-z0-9][a-z0-9_.-]{0,63}$/i', $code) !== 1
        ) {
            $code = match ($status) {
                400 => 'invalid_request',
                401 => 'unauthenticated',
                403 => 'forbidden',
                404 => 'not_found',
                409 => 'conflict',
                412 => 'precondition_failed',
                422 => 'validation_failed',
                429 => 'rate_limited',
                default => 'http_error',
            };
        }

        $message = $status >= 500 ? null : ($sourceError['message'] ?? null);
        if (is_string($message) === false || trim($message) === '') {
            $message = match ($status) {
                400 => 'The request is invalid.',
                401 => 'Authentication is required.',
                403 => 'You are not authorized to perform this action.',
                404 => 'The requested resource was not found.',
                409 => 'The request conflicts with current state.',
                412 => 'The request precondition failed.',
                422 => is_string($payload['message'] ?? null)
                    ? $payload['message']
                    : 'The submitted data is invalid.',
                429 => 'Too many requests. Please try again later.',
                default => $status >= 500
                    ? 'An unexpected server error occurred.'
                    : (is_string($payload['message'] ?? null)
                        ? $payload['message']
                        : 'The request could not be completed.'),
            };
        }

        $details = $status >= 500 ? null : ($sourceError['details'] ?? null);
        if (is_array($details) === false && is_array($payload['errors'] ?? null)) {
            $details = [
                'fields' => array_slice(
                    array_map('strval', array_keys($payload['errors'])),
                    0,
                    50,
                ),
            ];
        }

        // Rebuild the error object from the public contract; never forward
        // arbitrary keys from an exception or provider response.
        $normalizedError = [
            'code' => $code,
            'message' => $message,
        ];
        if (is_array($details)) {
            $safeDetails = self::safeDetails($details);
            if ($safeDetails !== []) {
                $normalizedError['details'] = $safeDetails;
            }
        }

        if ($status >= 500) {
            // 5xx responses are intentionally reduced to a minimal envelope.
            $payload = [
                'request_id' => $requestId,
                'message' => $message,
                'error' => $normalizedError,
            ];
        } else {
            $payload['error'] = $normalizedError;
            $payload['request_id'] = $requestId;
        }

        try {
            $response->setContent(json_encode(
                $payload,
                JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR,
            ));
        } catch (\JsonException) {
            return $response;
        }

        return $response;
    }

    private static function safeDetails(array $details): array
    {
        $allowedKeys = [
            'fields',
            'current_revision',
            'expected_revision',
            'actual_revision',
            'current_version',
            'expected_version',
            'actual_version',
            'resource_id',
            'operation_id',
            'conflict_type',
            'state',
            'status',
            'retry_after',
            'retry_after_seconds',
            'limit',
            'remaining',
            'count',
        ];
        $safe = [];

        foreach (array_slice($details, 0, 50, true) as $key => $value) {
            if (is_string($key) === false || in_array($key, $allowedKeys, true) === false) {
                continue;
            }

            if ($key === 'fields' && is_array($value) && array_is_list($value)) {
                $safe['fields'] = array_slice(
                    array_values(array_filter(
                        array_map(
                            static fn ($field): ?string => is_string($field)
                                ? mb_substr($field, 0, 128)
                                : null,
                            $value,
                        ),
                        static fn (?string $field): bool => $field !== null,
                    )),
                    0,
                    50,
                );

                continue;
            }

            if (is_string($value)) {
                $safe[$key] = mb_substr($value, 0, 128);
            } elseif (is_int($value) || is_float($value) || is_bool($value) || $value === null) {
                $safe[$key] = $value;
            }
        }

        return $safe;
    }
}
