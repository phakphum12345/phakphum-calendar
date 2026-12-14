<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;

class RosterAnalysisController extends Controller
{
    public function inspectWorkbook(Request $request): JsonResponse
    {
        $request->validate([
            'upload' => ['required', 'file', 'max:20480', 'extensions:xlsx,xlsm'],
        ]);

        return $this->forward($request, 'workbook');
    }

    public function inspectImage(Request $request): JsonResponse
    {
        $request->validate([
            'upload' => ['required', 'file', 'max:20480', 'extensions:jpg,jpeg,png,webp,tif,tiff'],
        ]);

        return $this->forward($request, 'image');
    }

    private function forward(Request $request, string $kind): JsonResponse
    {
        $baseUrl = rtrim((string) config('services.roster_analyzer.url'), '/');
        $token = (string) config('services.roster_analyzer.token');
        $upload = $request->file('upload');

        if ($baseUrl === '' || $token === '' || ! $upload instanceof UploadedFile) {
            return $this->failure(
                'roster_analyzer_unavailable',
                'Roster analysis is not configured.',
                503,
                $request,
            );
        }

        $contents = $upload->get();
        if (! is_string($contents) || $contents === '') {
            return $this->failure(
                'invalid_upload',
                'The uploaded source could not be read.',
                422,
                $request,
            );
        }

        $endpoint = $baseUrl.'/internal/v1/inspect/'.$kind;

        try {
            $upstream = Http::acceptJson()
                ->withToken($token)
                ->connectTimeout(5)
                ->timeout((int) config('services.roster_analyzer.timeout', 45))
                ->attach(
                    'upload',
                    $contents,
                    $upload->getClientOriginalName(),
                    ['Content-Type' => $upload->getMimeType() ?: 'application/octet-stream'],
                )
                ->post($endpoint);
        } catch (ConnectionException) {
            return $this->failure(
                'roster_analyzer_unavailable',
                'The roster processing service could not be reached.',
                503,
                $request,
            );
        }

        if ($upstream->status() === 413) {
            return $this->failure(
                'roster_source_too_large',
                'The uploaded source exceeds the processing limit.',
                413,
                $request,
            );
        }

        if ($upstream->status() === 504) {
            return $this->failure(
                'roster_analysis_timeout',
                'Roster source processing timed out. Please retry.',
                504,
                $request,
            );
        }

        if (! $upstream->successful()) {
            $status = in_array($upstream->status(), [400, 415, 422], true) ? 422 : 502;

            return $this->failure(
                $status === 422 ? 'invalid_roster_source' : 'roster_analysis_failed',
                $status === 422
                    ? 'The uploaded source could not be inspected.'
                    : 'The roster processing service returned an unexpected response.',
                $status,
                $request,
            );
        }

        $payload = $upstream->json();
        if (! is_array($payload) || ! isset($payload['schema_version'], $payload['source'])) {
            return $this->failure(
                'invalid_roster_analysis_response',
                'The roster processing service returned an invalid response.',
                502,
                $request,
            );
        }

        $payload['request_id'] = $request->attributes->get('request_id');

        return response()->json($payload);
    }

    private function failure(
        string $code,
        string $message,
        int $status,
        Request $request,
    ): JsonResponse {
        return response()->json([
            'error' => [
                'code' => $code,
                'message' => $message,
            ],
            'request_id' => $request->attributes->get('request_id'),
        ], $status);
    }
}
