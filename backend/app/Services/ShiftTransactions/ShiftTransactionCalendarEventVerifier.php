<?php

namespace App\Services\ShiftTransactions;

use App\Services\ShiftPay\ShiftPayFulfillmentScheduleMatcher;
use DateTimeImmutable;
use DateTimeZone;
use Throwable;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Symfony\Component\HttpKernel\Exception\AccessDeniedHttpException;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;
use Symfony\Component\HttpKernel\Exception\ServiceUnavailableHttpException;
use Symfony\Component\HttpKernel\Exception\UnauthorizedHttpException;

final class ShiftTransactionCalendarEventVerifier
{
    public function __construct(
        private readonly ShiftPayFulfillmentScheduleMatcher $scheduleMatcher,
        private readonly ShiftTransactionEffectiveScheduleSyncIdResolver $effectiveScheduleSyncIdResolver,
    ) {}

    /**
     * Verify provider state with a short-lived, user-authorized access token.
     * The token is never stored or included in a response or audit record.
     */
    public function verify(string $transactionId, object $actor, string $accessToken): array
    {
        if (strlen($accessToken) < 20 || strlen($accessToken) > 4096) {
            throw new UnauthorizedHttpException('Google', 'A valid Google Calendar access token is required.');
        }

        $transaction = DB::table('shift_transactions')->where('id', $transactionId)->first();
        if ($transaction === null) {
            abort(404, 'Shift transaction not found.');
        }
        if ((int) $transaction->created_by_user_id !== (int) $actor->id) {
            throw new AccessDeniedHttpException('Only the Calendar sync initiator may verify its Google events.');
        }
        if ($transaction->organization_id !== null) {
            $activeMembership = DB::table('organization_memberships')
                ->where('organization_id', $transaction->organization_id)
                ->where('user_id', $actor->id)
                ->where('status', 'active')
                ->exists();
            if (! $activeMembership) {
                throw new AccessDeniedHttpException('Active organization membership is required to verify this transaction.');
            }
        }
        if ($transaction->status !== 'approved' || $transaction->sync_status !== 'synced') {
            throw new ConflictHttpException('An approved transaction with completed Calendar writes is required.');
        }

        $creator = DB::table('users')->where('id', $transaction->created_by_user_id)->first();
        if ($creator === null || ! is_string($creator->google_subject) || $creator->google_subject === '') {
            throw new ConflictHttpException('The transaction owner has no linked Google identity.');
        }

        $this->assertAccessToken($accessToken, $creator->google_subject);

        $metadata = is_string($transaction->metadata)
            ? json_decode($transaction->metadata, true)
            : [];
        $scheduleId = is_array($metadata) ? ($metadata['schedule_id'] ?? null) : null;
        if (! is_string($scheduleId) || $scheduleId === '') {
            throw new ConflictHttpException('The source Schedule identity is missing; verification is unavailable.');
        }

        $scheduleRecord = DB::table('schedule_records')
            ->where('owner_user_id', $transaction->created_by_user_id)
            ->where('schedule_id', $scheduleId)
            ->where('state', 'live')
            ->first();
        if ($scheduleRecord === null || ! is_string($scheduleRecord->schedule_payload)) {
            throw new ConflictHttpException('The creator-owned canonical Schedule is unavailable.');
        }

        $timezone = $transaction->organization_id !== null
            ? DB::table('organizations')->where('id', $transaction->organization_id)->value('roster_timezone')
            : $creator->timezone;
        if (! is_string($timezone) || $timezone === '') {
            throw new ConflictHttpException('An authoritative roster timezone must be configured before verification.');
        }

        try {
            $payload = str_starts_with($scheduleRecord->schedule_payload, 'enc:v1:')
                ? Crypt::decryptString(substr($scheduleRecord->schedule_payload, strlen('enc:v1:')))
                : $scheduleRecord->schedule_payload;
            $canonicalSchedule = json_decode($payload, true, 512, JSON_THROW_ON_ERROR);
            new DateTimeZone($timezone);
        } catch (\Throwable) {
            throw new ConflictHttpException('The canonical Schedule or roster timezone is invalid.');
        }

        $transfers = DB::table('shift_transaction_transfers')
            ->where('transaction_id', $transactionId)
            ->orderBy('transfer_key')
            ->get();
        $mappings = DB::table('shift_transaction_calendar_events')
            ->where('transaction_id', $transactionId)
            ->orderBy('transfer_key')
            ->get()
            ->keyBy('transfer_key');

        if ($transfers->isEmpty() || $mappings->count() !== $transfers->count()) {
            throw new ConflictHttpException('Every transfer must have exactly one stored Calendar event mapping.');
        }

        $transfersForResolution = [];
        foreach ($transfers as $transfer) {
            $transfersForResolution[$transfer->transfer_key] =
                $this->normalizeStoredTransferForSchedule($transfer);
        }

        $verified = [];
        foreach ($transfers as $transfer) {
            $mapping = $mappings->get($transfer->transfer_key);
            if ($mapping === null || $mapping->provider !== 'google' ||
                ! is_string($mapping->calendar_id) || $mapping->calendar_id === '' ||
                ! is_string($mapping->sync_id) ||
                preg_match('/^sce-[a-f0-9]{32}$/', $mapping->sync_id) !== 1 ||
                ! is_string($mapping->event_id) || $mapping->event_id === '') {
                throw new ConflictHttpException('A transfer has an incomplete or legacy Google event mapping.');
            }

            $transferForResolution = $transfersForResolution[$transfer->transfer_key] ?? null;
            if (! is_array($transferForResolution)) {
                throw new ConflictHttpException('The persisted transfer identity is incomplete.');
            }
            $source = $this->scheduleMatcher->resolve(
                $canonicalSchedule,
                $scheduleId,
                $transferForResolution,
                $timezone,
            );
            if (($source['status'] ?? null) !== 'matched') {
                throw new ConflictHttpException('The transfer does not resolve to exactly one canonical source assignment.');
            }

            $effectiveIdentity = $this->effectiveScheduleSyncIdResolver->resolve(
                $canonicalSchedule,
                $scheduleId,
                array_values($transfersForResolution),
                $transfer->transfer_key,
                $timezone,
            );
            if (($effectiveIdentity['status'] ?? null) !== 'matched' ||
                ! is_string($effectiveIdentity['sync_id'] ?? null) ||
                ! hash_equals($effectiveIdentity['sync_id'], $mapping->sync_id)) {
                throw new ConflictHttpException('The Google event Sync ID does not identify the recipient assignment in the effective canonical Schedule.');
            }

            $expectedEventId = 'sce'.hash('sha256', $mapping->sync_id);
            if (! hash_equals($expectedEventId, $mapping->event_id)) {
                throw new ConflictHttpException('The stored Google Event ID does not match its deterministic Sync ID.');
            }

            $url = 'https://www.googleapis.com/calendar/v3/calendars/'.
                rawurlencode($mapping->calendar_id).'/events/'.rawurlencode($mapping->event_id);
            try {
                $response = Http::withToken($accessToken)
                    ->acceptJson()
                    ->timeout(10)
                    ->get($url);
            } catch (\Throwable) {
                throw new ServiceUnavailableHttpException(null, 'Google Calendar could not be reached for event verification.');
            }
            if ($response->status() === 401 || $response->status() === 403) {
                throw new UnauthorizedHttpException('Google', 'Google Calendar access is expired, revoked, or insufficient.');
            }
            if ($response->status() === 404 || $response->status() === 410) {
                throw new ConflictHttpException('A mapped Google Calendar event no longer exists.');
            }
            if (! $response->successful()) {
                throw new ServiceUnavailableHttpException(null, 'Google Calendar event verification is temporarily unavailable.');
            }

            $event = $response->json();
            if (! is_array($event) ||
                ($event['id'] ?? null) !== $mapping->event_id ||
                ($event['status'] ?? null) !== 'confirmed' ||
                ($event['extendedProperties']['private']['sceSyncId'] ?? null) !== $mapping->sync_id) {
                throw new ConflictHttpException('The Google Calendar event identity or managed Sync ID does not match.');
            }

            $eventEtag = $event['etag'] ?? null;
            if (! is_string($eventEtag) || $eventEtag === '' ||
                ($mapping->etag !== null && ! hash_equals($mapping->etag, $eventEtag))) {
                throw new ConflictHttpException('The Google Calendar event version changed after sync.');
            }

            $this->assertSameInstant($event['start']['dateTime'] ?? null, $transfer->starts_at);
            $this->assertSameInstant($event['end']['dateTime'] ?? null, $transfer->ends_at);

            $fingerprint = hash('sha256', json_encode([
                'provider' => 'google',
                'calendar_id' => $mapping->calendar_id,
                'event_id' => $mapping->event_id,
                'sync_id' => $mapping->sync_id,
                'source_schedule_fingerprint' => $scheduleRecord->fingerprint,
                'etag' => $eventEtag,
                'start' => $event['start']['dateTime'],
                'end' => $event['end']['dateTime'],
                'google_subject' => $creator->google_subject,
            ], JSON_THROW_ON_ERROR));
            $verified[] = [
                'transfer_key' => $transfer->transfer_key,
                'event_id' => $mapping->event_id,
                'etag' => $eventEtag,
                'fingerprint' => $fingerprint,
                'schedule_fingerprint' => $scheduleRecord->fingerprint,
            ];
        }

        return DB::transaction(function () use ($transactionId, $actor, $transaction, $creator, $verified): array {
            $locked = DB::table('shift_transactions')->where('id', $transactionId)->lockForUpdate()->first();
            if ($locked === null || $locked->status !== 'approved' || $locked->sync_status !== 'synced' ||
                (int) $locked->version !== (int) $transaction->version) {
                throw new ConflictHttpException('The transaction changed while Google events were being verified.');
            }

            foreach ($verified as $item) {
                $updated = DB::table('shift_transaction_calendar_events')
                    ->where('transaction_id', $transactionId)
                    ->where('transfer_key', $item['transfer_key'])
                    ->where('event_id', $item['event_id'])
                    ->update([
                        'verification_status' => 'verified',
                        'verified_google_subject' => $creator->google_subject,
                        'verified_etag' => $item['etag'],
                        'verification_fingerprint' => $item['fingerprint'],
                        'verified_schedule_fingerprint' => $item['schedule_fingerprint'],
                        'verified_at' => now(),
                        'updated_at' => now(),
                    ]);
                if ($updated !== 1) {
                    $stored = DB::table('shift_transaction_calendar_events')
                        ->where('transaction_id', $transactionId)
                        ->where('transfer_key', $item['transfer_key'])
                        ->first();
                    if ($stored === null ||
                        $stored->event_id !== $item['event_id'] ||
                        $stored->verification_status !== 'verified' ||
                        $stored->verification_fingerprint !== $item['fingerprint']) {
                        throw new ConflictHttpException('A Calendar event mapping changed during verification.');
                    }
                }
            }

            $nextVersion = (int) $locked->version + 1;
            $updated = DB::table('shift_transactions')
                ->where('id', $transactionId)
                ->where('version', $locked->version)
                ->update(['version' => $nextVersion, 'updated_at' => now()]);
            if ($updated !== 1) {
                throw new ConflictHttpException('Transaction version changed; reload and retry.');
            }

            DB::table('shift_transaction_events')->insert([
                'transaction_id' => $transactionId,
                'organization_id' => $locked->organization_id,
                'actor_user_id' => $actor->id,
                'event_type' => 'calendar_events_verified',
                'transaction_version' => $nextVersion,
                'event_data' => json_encode([
                    'provider' => 'google',
                    'verified_event_count' => count($verified),
                ], JSON_THROW_ON_ERROR),
                'occurred_at' => now(),
            ]);

            return [
                'transaction_id' => $transactionId,
                'verification_status' => 'verified',
                'verified_event_count' => count($verified),
                'verified_at' => now()->toISOString(),
            ];
        });
    }

    /**
     * Convert the UTC value returned by a SQL TIMESTAMP column into the
     * explicit-offset format required by canonical roster matching.
     */
    private function normalizeStoredTransferForSchedule(object $transfer): array
    {
        $normalized = (array) $transfer;
        $normalized['starts_at'] = $this->storedUtcTimestampAsIso8601($transfer->starts_at ?? null);
        $normalized['ends_at'] = $this->storedUtcTimestampAsIso8601($transfer->ends_at ?? null);

        return $normalized;
    }

    private function storedUtcTimestampAsIso8601(mixed $value): string
    {
        if (! is_string($value) ||
            preg_match('/^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}(?:\\.[0-9]{1,6})?$/', $value) !== 1) {
            throw new ConflictHttpException('A persisted transfer timestamp is not a valid UTC database value.');
        }

        try {
            $timestamp = new DateTimeImmutable($value, new DateTimeZone('UTC'));
        } catch (Throwable) {
            throw new ConflictHttpException('A persisted transfer timestamp is invalid.');
        }

        return $timestamp->format('Y-m-d\\TH:i:s.u\\Z');
    }

    private function assertAccessToken(string $accessToken, string $expectedSubject): void
    {
        try {
            $response = Http::asForm()->acceptJson()->timeout(8)->post(
                'https://oauth2.googleapis.com/tokeninfo',
                ['access_token' => $accessToken],
            );
        } catch (\Throwable) {
            throw new ServiceUnavailableHttpException(null, 'Google authorization verification is temporarily unavailable.');
        }
        if (! $response->successful()) {
            throw new UnauthorizedHttpException('Google', 'Google Calendar access token is invalid or expired.');
        }

        $claims = $response->json();
        $subject = is_array($claims) ? ($claims['sub'] ?? $claims['user_id'] ?? null) : null;
        $scopes = is_array($claims) && is_string($claims['scope'] ?? null)
            ? preg_split('/\s+/', trim($claims['scope']))
            : [];
        $requiredScopes = [
            'https://www.googleapis.com/auth/calendar.events.readonly',
            'https://www.googleapis.com/auth/calendar.events',
            'https://www.googleapis.com/auth/calendar.readonly',
        ];
        $allowedAudiences = config('services.google.allowed_client_ids', []);
        $audiences = is_array($claims)
            ? array_filter([$claims['aud'] ?? null, $claims['azp'] ?? null, $claims['issued_to'] ?? null])
            : [];
        $trustedAudience = array_intersect($audiences, is_array($allowedAudiences) ? $allowedAudiences : []);
        $expiresIn = is_array($claims) ? filter_var($claims['expires_in'] ?? null, FILTER_VALIDATE_INT) : false;

        if (! is_string($subject) || ! hash_equals($expectedSubject, $subject) ||
            ! is_array($scopes) || array_intersect($requiredScopes, $scopes) === [] ||
            $trustedAudience === [] || $expiresIn === false || $expiresIn <= 0) {
            throw new UnauthorizedHttpException('Google', 'Google Calendar access token identity, scope, audience, or expiry is invalid.');
        }
    }

    private function assertSameInstant(mixed $providerValue, mixed $storedValue): void
    {
        if (! is_string($providerValue) || ! is_string($storedValue)) {
            throw new ConflictHttpException('The Google event must have explicit start and end date-time values.');
        }
        if (preg_match('/(?:Z|[+-][0-9]{2}:[0-9]{2})$/', $providerValue) !== 1) {
            throw new ConflictHttpException('Google event date-time values must include an explicit UTC offset.');
        }
        try {
            $provider = new DateTimeImmutable($providerValue);
            $stored = new DateTimeImmutable($storedValue, new DateTimeZone('UTC'));
        } catch (\Throwable) {
            throw new ConflictHttpException('A Google event or transfer timestamp is invalid.');
        }
        if ($provider->getTimestamp() !== $stored->getTimestamp() ||
            $provider->format('u') !== $stored->format('u')) {
            throw new ConflictHttpException('The Google event time range does not match the persisted transfer.');
        }
    }
}
