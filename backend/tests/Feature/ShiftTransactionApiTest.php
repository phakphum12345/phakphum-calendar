<?php

namespace Tests\Feature;

use App\Contracts\GoogleIdentityTokenVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\Fakes\FakeGoogleIdentityTokenVerifier;
use Tests\TestCase;

class ShiftTransactionApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->app->instance(GoogleIdentityTokenVerifier::class, new FakeGoogleIdentityTokenVerifier([
            'alice-token' => ['sub' => 'google-alice', 'email' => 'alice@example.com', 'email_verified' => true, 'name' => 'Alice'],
            'bob-token' => ['sub' => 'google-bob', 'email' => 'bob@example.com', 'email_verified' => true, 'name' => 'Bob'],
            'outsider-token' => ['sub' => 'google-outsider', 'email' => 'outsider@example.com', 'email_verified' => true, 'name' => 'Outsider'],
            'manager-token' => ['sub' => 'google-manager', 'email' => 'manager@example.com', 'email_verified' => true, 'name' => 'Manager'],
        ]));
    }

    public function test_personal_give_up_is_persisted_and_has_append_only_events(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        // Keep the effective shift date inside the month queried below, even when CI runs on day one.
        $shiftStart = now()->startOfMonth()->addDay()->setTime(8, 0);
        $payload['transfers'][0]['starts_at'] = $shiftStart->toIso8601String();
        $payload['transfers'][0]['ends_at'] = $shiftStart->copy()->setTime(16, 0)->toIso8601String();
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'personal-001',
        ])->assertCreated()->json('data');

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $confirmed = $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))
            ->assertOk()->json('data');

        $this->assertSame('approved', $confirmed['status']);
        $this->assertTrue(collect($created['participants'])->firstWhere('role', 'requester')['is_current_user']);
        $this->assertFalse(collect($created['participants'])->firstWhere('role', 'recipient')['is_current_user']);
        $this->assertTrue(collect($confirmed['participants'])->firstWhere('role', 'recipient')['is_current_user']);
        $this->assertFalse(collect($confirmed['participants'])->firstWhere('role', 'requester')['is_current_user']);
        $this->assertDatabaseHas('shift_transaction_events', [
            'transaction_id' => $created['id'], 'event_type' => 'created', 'transaction_version' => 1,
        ]);
        $this->assertDatabaseHas('shift_transaction_events', [
            'transaction_id' => $created['id'], 'event_type' => 'confirm', 'transaction_version' => 3,
        ]);
        $this->assertSame(3, DB::table('shift_transaction_events')->where('transaction_id', $created['id'])->count());
        $this->getJson('/api/v1/shift-transactions?month='.now()->format('Y-m').'&staff_id=A&shift_type=morning&type=give_up', $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(1, 'data');
    }

    public function test_timeline_is_consistent_for_both_participants_and_idempotent_replay_adds_no_events(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $headers = [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'timeline-both-participants',
        ];

        $created = $this->postJson('/api/v1/shift-transactions', $payload, $headers)
            ->assertCreated()->json('data');

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))
            ->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))
            ->assertOk();

        $aliceHistory = $this->getJson(
            "/api/v1/shift-transactions/{$created['id']}",
            $this->auth('alice-token'),
        )->assertOk()->json('data');
        $bobHistory = $this->getJson(
            "/api/v1/shift-transactions/{$created['id']}",
            $this->auth('bob-token'),
        )->assertOk()->json('data');

        $this->assertSame($aliceHistory['timeline'], $bobHistory['timeline']);
        $this->assertSame(
            ['created', 'confirm', 'confirm'],
            collect($aliceHistory['timeline'])->pluck('event_type')->all(),
        );
        $this->assertSame(
            [1, 2, 3],
            collect($aliceHistory['timeline'])->pluck('transaction_version')->all(),
        );
        $this->assertSame(
            ['Alice', 'Alice', 'Bob'],
            collect($aliceHistory['timeline'])->pluck('actor_name')->all(),
        );
        $this->assertTrue(collect($aliceHistory['participants'])->firstWhere('role', 'requester')['is_current_user']);
        $this->assertFalse(collect($aliceHistory['participants'])->firstWhere('role', 'recipient')['is_current_user']);
        $this->assertFalse(collect($bobHistory['participants'])->firstWhere('role', 'requester')['is_current_user']);
        $this->assertTrue(collect($bobHistory['participants'])->firstWhere('role', 'recipient')['is_current_user']);

        $replayed = $this->postJson('/api/v1/shift-transactions', $payload, $headers)
            ->assertCreated()->json('data');
        $this->assertSame($created['id'], $replayed['id']);
        $this->assertSame($aliceHistory['timeline'], $replayed['timeline']);
        $this->assertSame(
            3,
            DB::table('shift_transaction_events')->where('transaction_id', $created['id'])->count(),
        );
    }

    public function test_month_filter_uses_effective_shift_date_instead_of_request_creation_date(): void
    {
        $this->travelTo(Carbon::parse('2026-11-15 12:00:00'));
        $this->signIn('alice-token');
        $this->signIn('bob-token');

        $payload = $this->giveUp();
        $payload['transfers'][0]['starts_at'] = '2026-12-01T08:00:00+07:00';
        $payload['transfers'][0]['ends_at'] = '2026-12-01T16:00:00+07:00';
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'effective-month-filter',
        ])->assertCreated()->json('data');

        $this->assertSame('2026-11', substr($created['created_at'], 0, 7));
        $this->getJson('/api/v1/shift-transactions?month=2026-11', $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/shift-transactions?month=2026-12', $this->auth('alice-token'))
            ->assertOk()->assertJsonCount(1, 'data');
    }

    public function test_personal_transaction_resolves_recipient_by_verified_email(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $payload['participants'] = [
            ['employee_id' => 'A', 'role' => 'requester'],
            ['email' => 'bob@example.com', 'employee_id' => 'B', 'role' => 'recipient'],
        ];

        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'personal-email-recipient',
        ])->assertCreated()->json('data');

        $this->assertDatabaseHas('shift_transaction_participants', [
            'transaction_id' => $created['id'],
            'user_id' => DB::table('users')->where('google_subject', 'google-bob')->value('id'),
            'employee_id' => 'B',
            'role' => 'recipient',
        ]);
    }

    public function test_personal_transaction_rejects_unverified_recipient_email(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        DB::table('users')->where('google_subject', 'google-bob')->update(['email_verified_at' => null]);
        $payload = $this->giveUp();
        $payload['participants'] = [
            ['employee_id' => 'A', 'role' => 'requester'],
            ['email' => 'bob@example.com', 'employee_id' => 'B', 'role' => 'recipient'],
        ];

        $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'unverified-recipient',
        ])->assertUnprocessable();
    }

    public function test_transaction_rejects_oversized_unicode_participant_email_before_email_validation(): void
    {
        $this->signIn('alice-token');
        $payload = $this->giveUp();
        $payload['participants'] = [
            ['employee_id' => 'A', 'role' => 'requester'],
            [
                'email' => str_repeat('é', 300).'@example.com',
                'employee_id' => 'B',
                'role' => 'recipient',
            ],
        ];

        $response = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'oversized-unicode-email',
        ])->assertUnprocessable();

        $errors = $response->json('errors')['participants.1.email'] ?? null;
        $this->assertCount(1, $errors);
        $this->assertStringContainsString('254', $errors[0]);
    }

    public function test_transaction_metadata_accepts_only_bounded_note_and_schedule_id(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $payload['metadata'] = [
            'note' => 'Please exchange this shift.',
            'schedule_id' => 'schedule-123',
        ];

        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'metadata-allowlist',
        ])->assertCreated()->json('data');

        $this->assertSame('Please exchange this shift.', $created['metadata']['note']);
        $this->assertSame('schedule-123', $created['metadata']['schedule_id']);
    }

    public function test_transaction_metadata_rejects_unknown_keys_and_oversized_values(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');

        $payload = $this->giveUp();
        $payload['metadata'] = ['access_token' => 'must-not-be-stored'];
        $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'metadata-unknown-key',
        ])->assertUnprocessable()->assertJsonValidationErrors('metadata');

        $payload = $this->giveUp();
        $payload['metadata'] = ['note' => str_repeat('n', 1001)];
        $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'metadata-note-too-long',
        ])->assertUnprocessable()->assertJsonValidationErrors('metadata.note');

        $payload = $this->giveUp();
        $payload['metadata'] = ['schedule_id' => str_repeat('s', 129)];
        $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'metadata-schedule-id-too-long',
        ])->assertUnprocessable()->assertJsonValidationErrors('metadata.schedule_id');
    }

    public function test_idempotency_replays_same_payload_and_rejects_key_reuse(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $first = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'same-key',
        ])->assertCreated()->json('data');
        $again = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'same-key',
        ])->assertCreated()->json('data');
        $this->assertSame($first['id'], $again['id']);

        $different = $payload;
        $different['metadata'] = ['note' => 'different'];
        $this->postJson('/api/v1/shift-transactions', $different, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'same-key',
        ])->assertConflict();
    }

    public function test_calendar_sync_does_not_complete_a_transaction_before_shift_fulfillment(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $payload['type'] = 'exchange_and_return';
        $payload['transfers'] = [
            ['id' => 'primary', 'shift_id' => 'shift-a', 'from_employee_id' => 'A', 'to_employee_id' => 'B', 'shift_code' => 'late', 'starts_at' => now()->subDays(2)->toIso8601String(), 'ends_at' => now()->subDay()->toIso8601String(), 'purpose' => 'primary'],
            ['id' => 'return', 'shift_id' => 'shift-b', 'from_employee_id' => 'B', 'to_employee_id' => 'A', 'shift_code' => 'morning', 'starts_at' => now()->subDay()->toIso8601String(), 'ends_at' => now()->subHours(2)->toIso8601String(), 'purpose' => 'return_shift'],
        ];
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'return-flow',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/start", ['preview_confirmed' => true], $this->auth('alice-token'))->assertOk();
        $synced = $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", ['calendar_event_ids' => ['google-event-1', 'google-event-2']], $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertSame('approved', $synced['status']);
        $this->assertSame('synced', $synced['sync_status']);
        $this->assertCount(2, $synced['calendar_events']);
        $this->assertSame(['legacy', 'legacy'], collect($synced['calendar_events'])->pluck('provider')->all());
        $this->assertSame(['completed'], collect($synced['sync_attempts'])->pluck('status')->all());
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", ['calendar_event_ids' => ['google-event-1', 'google-event-2']], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", ['calendar_event_ids' => ['different-event-1', 'different-event-2']], $this->auth('alice-token'))->assertConflict();
        $this->assertSame(2, DB::table('shift_transaction_calendar_events')->where('transaction_id', $created['id'])->count());
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/fulfill", ['transfer_id' => 'primary'], $this->auth('alice-token'))->assertForbidden();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/fulfill", ['transfer_id' => 'primary'], $this->auth('bob-token'))->assertConflict();
        $partial = $this->getJson("/api/v1/shift-transactions/{$created['id']}", $this->auth('bob-token'))->assertOk()->json('data');
        $this->assertSame('approved', $partial['status']);
        $this->assertSame(0, collect($partial['transfers'])->whereNotNull('fulfilled_at')->count());
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/fulfill", ['transfer_id' => 'return'], $this->auth('alice-token'))->assertConflict();
        $complete = $this->getJson("/api/v1/shift-transactions/{$created['id']}", $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame('approved', $complete['status']);
    }

    public function test_personal_history_is_not_visible_to_an_unrelated_account(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $this->signIn('outsider-token');
        $created = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'private-history',
        ])->assertCreated()->json('data');
        $this->getJson("/api/v1/shift-transactions/{$created['id']}", $this->auth('outsider-token'))->assertForbidden();
    }

    public function test_unrelated_account_cannot_read_or_mutate_personal_transaction_or_sync_state(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $this->signIn('outsider-token');

        $created = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'outsider-transaction-boundary',
        ])->assertCreated()->json('data');
        $transactionId = $created['id'];

        $this->getJson(
            "/api/v1/shift-transactions/{$transactionId}",
            $this->auth('outsider-token'),
        )->assertForbidden();

        $actions = [
            ['confirm', []],
            ['reject', ['reason' => 'not a participant']],
            ['approve', []],
            ['reject-by-approver', ['reason' => 'not a manager']],
            ['cancel', []],
            ['calendar-sync/start', ['preview_confirmed' => true]],
            ['calendar-sync/complete', ['calendar_event_ids' => ['outsider-event']]],
            ['calendar-sync/verify', ['google_access_token' => str_repeat('x', 24)]],
            ['calendar-sync/fail', ['reason' => 'outsider attempt']],
            ['fulfill', ['transfer_id' => 'transfer-1']],
        ];

        foreach ($actions as [$action, $payload]) {
            $this->postJson(
                "/api/v1/shift-transactions/{$transactionId}/{$action}",
                $payload,
                $this->auth('outsider-token'),
            )->assertForbidden();
        }

        $this->assertDatabaseHas('shift_transactions', [
            'id' => $transactionId,
            'status' => 'pending_response',
            'sync_status' => 'not_started',
            'version' => 1,
        ]);
        $this->assertDatabaseCount('shift_transaction_events', 1);
        $this->assertDatabaseCount('shift_transaction_sync_attempts', 0);
        $this->assertDatabaseHas('shift_transaction_transfers', [
            'transaction_id' => $transactionId,
            'transfer_key' => 'transfer-1',
            'fulfilled_at' => null,
        ]);
    }

    public function test_calendar_sync_failure_is_recorded_and_retryable(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $created = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'sync-failure',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/start", ['preview_confirmed' => true], $this->auth('alice-token'))->assertOk();
        $failed = $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/fail", ['reason' => 'provider timeout'], $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertSame('failed', $failed['sync_status']);
        $this->assertContains('sync_fail', collect($failed['timeline'])->pluck('event_type')->all());
        $this->assertSame(['failed'], collect($failed['sync_attempts'])->pluck('status')->all());

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/start", ['preview_confirmed' => true], $this->auth('alice-token'))->assertOk();
        $transferId = $created['transfers'][0]['transfer_key'];
        $retried = $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", [
            'calendar_events' => [[
                'transfer_id' => $transferId,
                'provider' => 'google',
                'calendar_id' => 'primary',
                'event_id' => 'google-event-retry',
                'sync_id' => 'canonical-sync-id-123',
                'etag' => 'etag-123',
            ]],
        ], $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame('synced', $retried['sync_status']);
        $this->assertSame(['failed', 'completed'], collect($retried['sync_attempts'])->pluck('status')->all());
        $this->assertSame('google', $retried['calendar_events'][0]['provider']);
        $this->assertSame($transferId, $retried['calendar_events'][0]['transfer_key']);
        $this->assertSame('canonical-sync-id-123', $retried['calendar_events'][0]['sync_id']);
    }

    public function test_server_verification_rejects_a_google_token_for_a_different_account(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $created = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'verify-wrong-account',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/start", ['preview_confirmed' => true], $this->auth('alice-token'))->assertOk();

        $transferId = $created['transfers'][0]['transfer_key'];
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", [
            'calendar_events' => [[
                'transfer_id' => $transferId,
                'provider' => 'google',
                'calendar_id' => 'primary',
                'event_id' => 'sce'.hash('sha256', 'sce-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
                'sync_id' => 'sce-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            ]],
        ], $this->auth('alice-token'))->assertOk();

        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo' => Http::response([
                'sub' => 'google-bob',
                'scope' => 'https://www.googleapis.com/auth/calendar.events.readonly',
                'aud' => 'calendar-test-client.apps.googleusercontent.com',
                'expires_in' => '1800',
            ], 200),
        ]);

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/verify", [
            'google_access_token' => 'short-lived-google-access-token-value',
        ], $this->auth('alice-token'))->assertUnauthorized();

        $stored = DB::table('shift_transaction_calendar_events')
            ->where('transaction_id', $created['id'])->first();
        $this->assertSame('unverified', $stored->verification_status);
        $this->assertNull($stored->verified_at);
    }

    public function test_server_verification_reads_google_event_and_enables_recipient_fulfillment(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');

        $scheduleId = 'schedule-verify';
        $rosterDate = '2026-11-27';
        $shiftId = hash('sha256', implode('|', [
            $scheduleId, $rosterDate, 'A', 'night',
        ]));
        $schedule = [
            'format' => 'shift-tools.canonical-schedule',
            'version' => 1,
            'schedule' => [
                'id' => $scheduleId,
                'name' => 'Verification roster',
                'departments' => [['id' => 'ward', 'code' => 'WARD', 'name' => 'Ward']],
                'employees' => [
                    ['id' => 'employee-a', 'employeeCode' => 'A', 'firstName' => 'Alice', 'lastName' => 'Nurse', 'nickname' => '', 'departmentId' => 'ward'],
                    ['id' => 'employee-b', 'employeeCode' => 'B', 'firstName' => 'Bob', 'lastName' => 'Nurse', 'nickname' => '', 'departmentId' => 'ward'],
                ],
                'shiftTypes' => [[
                    'id' => 'night',
                    'code' => 'N',
                    'name' => 'Night',
                    'startTimeMicroseconds' => 72000000000,
                    'endTimeMicroseconds' => 28800000000,
                ]],
                'months' => [[
                    'month' => '2026-11-01T00:00:00.000',
                    'days' => [[
                        'date' => $rosterDate.'T00:00:00.000',
                        'assignments' => [[
                            'employeeId' => 'employee-a',
                            'shiftTypeId' => 'night',
                            'location' => 'Ward A',
                        ]],
                    ]],
                ]],
            ],
        ];
        $aliceId = DB::table('users')->where('google_subject', 'google-alice')->value('id');
        DB::table('users')->where('id', $aliceId)->update(['timezone' => 'Asia/Bangkok']);
        $encodedSchedule = json_encode($schedule, JSON_THROW_ON_ERROR);
        DB::table('schedule_records')->insert([
            'owner_user_id' => $aliceId,
            'schedule_id' => $scheduleId,
            'generation' => 1,
            'state' => 'live',
            'schedule_payload' => 'enc:v1:'.Crypt::encryptString($encodedSchedule),
            'fingerprint' => hash('sha256', $encodedSchedule),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $payload = $this->giveUp();
        $payload['metadata'] = ['schedule_id' => $scheduleId];
        $payload['transfers'][0] = [
            'id' => 'transfer-verify',
            'shift_id' => $shiftId,
            'from_employee_id' => 'A',
            'to_employee_id' => 'B',
            'shift_code' => 'N',
            'shift_type_id' => 'night',
            'location' => 'Ward A',
            'starts_at' => '2026-11-27T13:00:00Z',
            'ends_at' => '2026-11-28T01:00:00Z',
            'purpose' => 'give_up',
        ];
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'verify-google-event-success',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/start", ['preview_confirmed' => true], $this->auth('alice-token'))->assertOk();

        $sourceSideSyncId = 'sce-'.substr(hash('sha256', implode('|', [
            $scheduleId, $rosterDate, 'employee-a', 'night', '0',
        ])), 0, 32);
        $syncId = 'sce-'.substr(hash('sha256', implode('|', [
            $scheduleId, $rosterDate, 'employee-b', 'night', '0',
        ])), 0, 32);
        $eventId = 'sce'.hash('sha256', $sourceSideSyncId);
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", [
            'calendar_events' => [[
                'transfer_id' => 'transfer-verify',
                'provider' => 'google',
                'calendar_id' => 'primary',
                'event_id' => $eventId,
                'sync_id' => $syncId,
                'etag' => 'google-etag-before-verification',
            ]],
        ], $this->auth('alice-token'))->assertOk();

        config(['services.google.allowed_client_ids' => ['calendar-test-client.apps.googleusercontent.com']]);
        $providerEtag = 'google-etag-after-sync';
        $providerStatus = 200;
        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo' => Http::response([
                'sub' => 'google-alice',
                'scope' => 'https://www.googleapis.com/auth/calendar.events.readonly',
                'aud' => 'calendar-test-client.apps.googleusercontent.com',
                'expires_in' => '1800',
            ], 200),
            'https://www.googleapis.com/calendar/v3/calendars/primary/events/*' => function () use (&$eventId, &$syncId, &$providerEtag, &$providerStatus) {
                return Http::response([
                    'id' => $eventId,
                    'status' => 'confirmed',
                    'etag' => $providerEtag,
                    'extendedProperties' => ['private' => ['sceSyncId' => $syncId]],
                    'start' => ['dateTime' => '2026-11-27T20:00:00+07:00'],
                    'end' => ['dateTime' => '2026-11-28T08:00:00+07:00'],
                ], $providerStatus);
            },
        ]);

        // A syntactically valid event derived from the source employee must not
        // pass: the server derives the recipient-side identity independently.
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/verify", [
            'google_access_token' => 'short-lived-google-access-token-value',
        ], $this->auth('alice-token'))->assertConflict();

        $eventId = 'sce'.hash('sha256', $syncId);
        DB::table('shift_transaction_calendar_events')
            ->where('transaction_id', $created['id'])
            ->where('transfer_key', 'transfer-verify')
            ->update(['sync_id' => $syncId, 'event_id' => $eventId]);

        // A deleted or inaccessible provider event must not be marked verified.
        $providerStatus = 404;
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/verify", [
            'google_access_token' => 'short-lived-google-access-token-value',
        ], $this->auth('alice-token'))->assertConflict();

        $this->assertDatabaseHas('shift_transaction_calendar_events', [
            'transaction_id' => $created['id'],
            'transfer_key' => 'transfer-verify',
            'verification_status' => 'unverified',
            'verified_at' => null,
        ]);
        $providerStatus = 200;

        // The provider event was modified after the Calendar write. Its ETag
        // must match the version captured during sync before fulfillment is enabled.
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/verify", [
            'google_access_token' => 'short-lived-google-access-token-value',
        ], $this->auth('alice-token'))->assertConflict();

        $this->assertDatabaseHas('shift_transaction_calendar_events', [
            'transaction_id' => $created['id'],
            'transfer_key' => 'transfer-verify',
            'verification_status' => 'unverified',
            'verified_at' => null,
        ]);

        $providerEtag = 'google-etag-before-verification';

        $verification = $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/verify", [
            'google_access_token' => 'short-lived-google-access-token-value',
        ], $this->auth('alice-token'));
        $this->assertSame(200, $verification->status(), $verification->getContent());
        $verification->assertJsonPath('data.verification_status', 'verified')
            ->assertJsonPath('data.verified_event_count', 1);

        $this->assertDatabaseHas('shift_transaction_calendar_events', [
            'transaction_id' => $created['id'],
            'transfer_key' => 'transfer-verify',
            'verification_status' => 'verified',
            'verified_google_subject' => 'google-alice',
            'verified_etag' => 'google-etag-before-verification',
            'verified_schedule_fingerprint' => hash('sha256', $encodedSchedule),
        ]);

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/fulfill", [
            'transfer_id' => 'transfer-verify',
        ], $this->auth('bob-token'))->assertOk()
            ->assertJsonPath('data.status', 'completed');
    }

    public function test_exchange_and_return_completes_only_after_both_recipients_fulfill_their_transfer(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');

        $payload = $this->giveUp();
        $payload['type'] = 'exchange_and_return';
        $payload['transfers'] = [
            [
                'id' => 'primary',
                'shift_id' => 'shift-a',
                'from_employee_id' => 'A',
                'to_employee_id' => 'B',
                'shift_code' => 'late',
                'starts_at' => now()->subDays(2)->toIso8601String(),
                'ends_at' => now()->subDay()->toIso8601String(),
                'purpose' => 'primary',
            ],
            [
                'id' => 'return',
                'shift_id' => 'shift-b',
                'from_employee_id' => 'B',
                'to_employee_id' => 'A',
                'shift_code' => 'morning',
                'starts_at' => now()->subDay()->toIso8601String(),
                'ends_at' => now()->subHours(2)->toIso8601String(),
                'purpose' => 'return_shift',
            ],
        ];

        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'exchange-return-fulfillment',
        ])->assertCreated()->json('data');

        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/confirm",
            [],
            $this->auth('alice-token'),
        )->assertOk();
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/confirm",
            [],
            array_merge($this->auth('bob-token'), ['X-Request-ID' => 'transaction-confirm-456']),
        )->assertOk();
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/calendar-sync/start",
            ['preview_confirmed' => true],
            $this->auth('alice-token'),
        )->assertOk();

        $synced = $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete",
            [
                'calendar_events' => [
                    [
                        'transfer_id' => 'primary',
                        'provider' => 'google',
                        'calendar_id' => 'primary',
                        'event_id' => 'exchange-primary-event',
                        'sync_id' => 'exchange-primary-sync',
                        'etag' => 'etag-primary',
                    ],
                    [
                        'transfer_id' => 'return',
                        'provider' => 'google',
                        'calendar_id' => 'primary',
                        'event_id' => 'exchange-return-event',
                        'sync_id' => 'exchange-return-sync',
                        'etag' => 'etag-return',
                    ],
                ],
            ],
            $this->auth('alice-token'),
        )->assertOk()->json('data');

        $this->assertSame('approved', $synced['status']);
        $this->assertSame('synced', $synced['sync_status']);
        $this->assertCount(2, $synced['calendar_events']);

        // This test isolates the fulfillment state machine after the independent
        // verification boundary has been satisfied by trusted server-side evidence.
        DB::table('shift_transaction_calendar_events')
            ->where('transaction_id', $created['id'])
            ->update([
                'verification_status' => 'verified',
                'verified_at' => now(),
            ]);

        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'primary'],
            $this->auth('alice-token'),
        )->assertForbidden();
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'return'],
            $this->auth('bob-token'),
        )->assertForbidden();

        $partial = $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'primary'],
            $this->auth('bob-token'),
        )->assertOk()->assertJsonPath('data.status', 'approved')->json('data');

        $this->assertSame('approved', $partial['status']);
        $this->assertSame('synced', $partial['sync_status']);
        $this->assertNotNull(collect($partial['transfers'])->firstWhere('transfer_key', 'primary')['fulfilled_at']);
        $this->assertNull(collect($partial['transfers'])->firstWhere('transfer_key', 'return')['fulfilled_at']);

        // Replaying one completed leg is idempotent and cannot complete the
        // transaction while the reciprocal return obligation remains outstanding.
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'primary'],
            $this->auth('bob-token'),
        )->assertOk()
            ->assertJsonPath('data.status', 'approved')
            ->assertJsonPath('data.sync_status', 'synced');
        $storedBeforeReturn = DB::table('shift_transactions')->where('id', $created['id'])->first();
        $this->assertSame('approved', $storedBeforeReturn->status);
        $this->assertSame('synced', $storedBeforeReturn->sync_status);
        $this->assertSame(
            1,
            DB::table('shift_transaction_events')
                ->where('transaction_id', $created['id'])
                ->where('event_type', 'fulfill')
                ->count(),
        );

        $complete = $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'return'],
            $this->auth('alice-token'),
        )->assertOk()->assertJsonPath('data.status', 'completed')->json('data');

        $this->assertNotNull(collect($complete['transfers'])->firstWhere('transfer_key', 'primary')['fulfilled_at']);
        $this->assertNotNull(collect($complete['transfers'])->firstWhere('transfer_key', 'return')['fulfilled_at']);
        $returnFulfillment = $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'return'],
            $this->auth('alice-token'),
        );
        $this->assertSame(200, $returnFulfillment->status(), $returnFulfillment->getContent());
        $returnFulfillment->assertJsonPath('data.status', 'completed');
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'primary'],
            $this->auth('alice-token'),
        )->assertForbidden();
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/fulfill",
            ['transfer_id' => 'primary'],
            $this->auth('bob-token'),
        )->assertOk()->assertJsonPath('data.status', 'completed');
        $this->assertSame(
            2,
            DB::table('shift_transaction_events')
                ->where('transaction_id', $created['id'])
                ->where('event_type', 'fulfill')
                ->count(),
        );
    }

    public function test_calendar_sync_requires_one_distinct_mapping_for_each_transfer_leg(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $payload['type'] = 'exchange_and_return';
        $payload['transfers'] = [
            ['id' => 'primary', 'shift_id' => 'shift-a', 'from_employee_id' => 'A', 'to_employee_id' => 'B', 'shift_code' => 'late', 'starts_at' => now()->subDays(2)->toIso8601String(), 'ends_at' => now()->subDay()->toIso8601String(), 'purpose' => 'primary'],
            ['id' => 'return', 'shift_id' => 'shift-b', 'from_employee_id' => 'B', 'to_employee_id' => 'A', 'shift_code' => 'morning', 'starts_at' => now()->subDay()->toIso8601String(), 'ends_at' => now()->subHours(2)->toIso8601String(), 'purpose' => 'return_shift'],
        ];
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'sync-partial-mapping',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/start", ['preview_confirmed' => true], $this->auth('alice-token'))->assertOk();

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", [
            'calendar_events' => [[
                'transfer_id' => 'primary',
                'provider' => 'google',
                'event_id' => 'only-one-event',
            ]],
        ], $this->auth('alice-token'))->assertUnprocessable();

        $this->postJson("/api/v1/shift-transactions/{$created['id']}/calendar-sync/complete", [
            'calendar_events' => [
                ['transfer_id' => 'primary', 'provider' => 'google', 'event_id' => 'duplicate-event'],
                ['transfer_id' => 'return', 'provider' => 'google', 'event_id' => 'duplicate-event'],
            ],
        ], $this->auth('alice-token'))->assertUnprocessable();

        $pending = $this->getJson("/api/v1/shift-transactions/{$created['id']}", $this->auth('alice-token'))->assertOk()->json('data');
        $this->assertSame('pending', $pending['sync_status']);
        $this->assertSame(['started'], collect($pending['sync_attempts'])->pluck('status')->all());
        $this->assertCount(0, $pending['calendar_events']);
    }

    public function test_organization_transaction_requires_membership_and_approver_role(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $this->signIn('manager-token');
        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology', 'employee_id' => 'A',
        ], $this->auth('alice-token'))->assertCreated()->json('data');
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'], 'user_id' => DB::table('users')->where('google_subject', 'google-bob')->value('id'),
            'employee_id' => 'B', 'role' => 'staff', 'status' => 'active', 'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('organization_memberships')->insert([
            'organization_id' => $organization['id'], 'user_id' => DB::table('users')->where('google_subject', 'google-manager')->value('id'),
            'employee_id' => 'M', 'role' => 'admin', 'status' => 'active', 'created_at' => now(), 'updated_at' => now(),
        ]);
        $payload = $this->giveUp();
        $payload['participants'] = [
            ['employee_id' => 'A', 'role' => 'requester'],
            [
                'user_id' => DB::table('users')->where('google_subject', 'google-bob')->value('id'),
                'employee_id' => 'B',
                'role' => 'recipient',
            ],
        ];
        $payload['mode'] = 'organization';
        $payload['organization_id'] = $organization['id'];
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'org-transaction',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('alice-token'))->assertOk();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/confirm", [], $this->auth('bob-token'))->assertOk();
        $this->assertSame('pending_approval', $this->getJson("/api/v1/shift-transactions/{$created['id']}", $this->auth('alice-token'))->json('data.status'));
        $this->getJson("/api/v1/shift-transactions/{$created['id']}", $this->auth('outsider-token'))->assertForbidden();
        $this->postJson("/api/v1/shift-transactions/{$created['id']}/approve", [], $this->auth('manager-token'))->assertOk();
    }

    public function test_organization_transaction_rejects_outsiders_and_revoked_participants_without_mutation(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $this->signIn('manager-token');
        $this->signIn('outsider-token');

        $organization = $this->postJson('/api/v1/organizations', [
            'name' => 'Radiology',
            'employee_id' => 'A',
        ], $this->auth('alice-token'))->assertCreated()->json('data');

        $bobId = (int) DB::table('users')->where('google_subject', 'google-bob')->value('id');
        $managerId = (int) DB::table('users')->where('google_subject', 'google-manager')->value('id');
        DB::table('organization_memberships')->insert([
            [
                'organization_id' => $organization['id'], 'user_id' => $bobId,
                'employee_id' => 'B', 'role' => 'staff', 'status' => 'active',
                'created_at' => now(), 'updated_at' => now(),
            ],
            [
                'organization_id' => $organization['id'], 'user_id' => $managerId,
                'employee_id' => 'M', 'role' => 'admin', 'status' => 'active',
                'created_at' => now(), 'updated_at' => now(),
            ],
        ]);

        $payload = $this->giveUp();
        $payload['mode'] = 'organization';
        $payload['organization_id'] = $organization['id'];
        $payload['participants'] = [
            ['employee_id' => 'A', 'role' => 'requester'],
            ['user_id' => $bobId, 'employee_id' => 'B', 'role' => 'recipient'],
        ];
        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'organization-outsider-boundary',
        ])->assertCreated()->json('data');
        $transactionId = $created['id'];

        $this->getJson(
            "/api/v1/shift-transactions?mode=organization&organization_id={$organization['id']}",
            $this->auth('outsider-token'),
        )->assertForbidden();
        $this->getJson(
            "/api/v1/shift-transactions/{$transactionId}",
            $this->auth('outsider-token'),
        )->assertForbidden();

        $actions = [
            ['confirm', []],
            ['reject', ['reason' => 'not a participant']],
            ['approve', []],
            ['reject-by-approver', ['reason' => 'not an approver']],
            ['cancel', []],
            ['calendar-sync/start', ['preview_confirmed' => true]],
            ['calendar-sync/complete', ['calendar_event_ids' => ['outsider-event']]],
            ['calendar-sync/verify', ['google_access_token' => str_repeat('x', 24)]],
            ['calendar-sync/fail', ['reason' => 'outsider attempt']],
            ['fulfill', ['transfer_id' => 'transfer-1']],
        ];
        foreach ($actions as [$action, $body]) {
            $this->postJson(
                "/api/v1/shift-transactions/{$transactionId}/{$action}",
                $body,
                $this->auth('outsider-token'),
            )->assertForbidden();
        }

        $this->assertDatabaseHas('shift_transactions', [
            'id' => $transactionId,
            'organization_id' => $organization['id'],
            'status' => 'pending_response',
            'sync_status' => 'not_started',
            'version' => 1,
        ]);
        $this->assertDatabaseCount('shift_transaction_events', 1);
        $this->assertDatabaseCount('shift_transaction_sync_attempts', 0);

        // A former participant loses organization-scoped access immediately
        // after membership revocation; participant history is not a bypass.
        DB::table('organization_memberships')
            ->where('organization_id', $organization['id'])
            ->where('user_id', $bobId)
            ->update(['status' => 'inactive', 'updated_at' => now()]);
        $this->getJson(
            "/api/v1/shift-transactions/{$transactionId}",
            $this->auth('bob-token'),
        )->assertForbidden();
        $this->postJson(
            "/api/v1/shift-transactions/{$transactionId}/confirm",
            [],
            $this->auth('bob-token'),
        )->assertForbidden();

        $this->assertDatabaseHas('shift_transactions', [
            'id' => $transactionId,
            'status' => 'pending_response',
            'sync_status' => 'not_started',
            'version' => 1,
        ]);
        $this->assertDatabaseCount('shift_transaction_events', 1);
        $this->assertDatabaseCount('shift_transaction_sync_attempts', 0);
    }

    public function test_rejection_and_requester_cancellation_are_recorded_in_history(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');

        $rejected = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'reject-flow',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$rejected['id']}/reject", ['reason' => 'Cannot cover this shift'], $this->auth('bob-token'))
            ->assertOk();
        $rejectedHistory = $this->getJson("/api/v1/shift-transactions/{$rejected['id']}", $this->auth('alice-token'))
            ->assertOk()->json('data');
        $this->assertSame('rejected', $rejectedHistory['status']);
        $this->assertContains('reject', collect($rejectedHistory['timeline'])->pluck('event_type')->all());

        $cancelled = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token', 'Idempotency-Key' => 'cancel-flow',
        ])->assertCreated()->json('data');
        $this->postJson("/api/v1/shift-transactions/{$cancelled['id']}/cancel", [], $this->auth('alice-token'))
            ->assertOk();
        $cancelledHistory = $this->getJson("/api/v1/shift-transactions/{$cancelled['id']}", $this->auth('bob-token'))
            ->assertOk()->json('data');
        $this->assertSame('cancelled', $cancelledHistory['status']);
        $this->assertContains('cancel', collect($cancelledHistory['timeline'])->pluck('event_type')->all());
    }

    public function test_transaction_lifecycle_enqueues_idempotent_notifications_for_other_participants(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();

        $created = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'notification-lifecycle',
            'X-Request-ID' => 'transaction-create-123',
        ])->assertCreated()->json('data');

        $aliceId = (int) DB::table('users')->where('google_subject', 'google-alice')->value('id');
        $bobId = (int) DB::table('users')->where('google_subject', 'google-bob')->value('id');
        $this->assertDatabaseHas('notification_outbox', [
            'user_id' => $bobId,
            'notification_type' => 'shift_transaction.created',
            'idempotency_key' => "shift-transaction:{$created['id']}:created:{$bobId}",
            'status' => 'pending',
        ]);
        $this->assertSame(
            1,
            DB::table('notification_outbox')
                ->where('user_id', $bobId)
                ->where('notification_type', 'shift_transaction.created')
                ->count(),
        );
        $createdNotification = DB::table('notification_outbox')
            ->where('user_id', $bobId)
            ->where('notification_type', 'shift_transaction.created')
            ->first();
        $createdPayload = json_decode($createdNotification->payload, true, 512, JSON_THROW_ON_ERROR);
        $this->assertSame('New shift request', $createdPayload['title']);
        $this->assertSame("shift-transaction:{$created['id']}:v1", $createdPayload['tag']);
        $this->assertSame('../', $createdPayload['url']);
        $this->assertSame('transaction-create-123', $createdNotification->request_id);

        // Replaying the idempotent create request must not enqueue again.
        $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'notification-lifecycle',
            'X-Request-ID' => 'transaction-replay-456',
        ])->assertCreated();
        $this->assertSame(
            'transaction-create-123',
            DB::table('notification_outbox')
                ->where('user_id', $bobId)
                ->where('notification_type', 'shift_transaction.created')
                ->value('request_id'),
        );
        $this->assertSame(
            1,
            DB::table('notification_outbox')
                ->where('user_id', $bobId)
                ->where('notification_type', 'shift_transaction.created')
                ->count(),
        );

        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/confirm",
            [],
            array_merge($this->auth('bob-token'), ['X-Request-ID' => 'transaction-confirm-456']),
        )->assertOk();
        $confirmKey = "shift-transaction:{$created['id']}:v2:confirm:{$aliceId}";
        $this->assertDatabaseHas('notification_outbox', [
            'user_id' => $aliceId,
            'notification_type' => 'shift_transaction.confirm',
            'idempotency_key' => $confirmKey,
            'request_id' => 'transaction-confirm-456',
            'status' => 'pending',
        ]);

        // Replaying an already-confirmed transition is a no-op.
        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/confirm",
            [],
            $this->auth('bob-token'),
        )->assertOk();
        $this->assertSame(
            1,
            DB::table('notification_outbox')
                ->where('user_id', $aliceId)
                ->where('idempotency_key', $confirmKey)
                ->count(),
        );

        $this->postJson(
            "/api/v1/shift-transactions/{$created['id']}/cancel",
            [],
            $this->auth('alice-token'),
        )->assertOk();
        $this->assertDatabaseHas('notification_outbox', [
            'user_id' => $bobId,
            'notification_type' => 'shift_transaction.cancel',
            'idempotency_key' => "shift-transaction:{$created['id']}:v3:cancel:{$bobId}",
            'status' => 'pending',
        ]);
        $this->assertSame(
            0,
            DB::table('notification_outbox')
                ->where('user_id', $aliceId)
                ->where('notification_type', 'shift_transaction.created')
                ->count(),
        );
    }

    public function test_transfer_context_for_shift_pay_evidence_is_persisted_and_returned(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $payload = $this->giveUp();
        $payload['metadata'] = ['schedule_id' => 'schedule-main'];
        $payload['transfers'][0]['shift_type_id'] = 'night-duty';
        $payload['transfers'][0]['location'] = 'ward-3';

        $response = $this->postJson('/api/v1/shift-transactions', $payload, [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'shift-pay-context-001',
        ])->assertCreated()
            ->assertJsonPath('data.metadata.schedule_id', 'schedule-main')
            ->assertJsonPath('data.transfers.0.shift_type_id', 'night-duty')
            ->assertJsonPath('data.transfers.0.location', 'ward-3');

        $this->assertDatabaseHas('shift_transaction_transfers', [
            'transaction_id' => $response->json('data.id'),
            'shift_type_id' => 'night-duty',
            'location' => 'ward-3',
        ]);
    }

    public function test_legacy_transfer_without_shift_pay_context_remains_compatible(): void
    {
        $this->signIn('alice-token');
        $this->signIn('bob-token');
        $response = $this->postJson('/api/v1/shift-transactions', $this->giveUp(), [
            'Authorization' => 'Bearer alice-token',
            'Idempotency-Key' => 'shift-pay-context-legacy-001',
        ])->assertCreated()
            ->assertJsonPath('data.transfers.0.shift_type_id', null)
            ->assertJsonPath('data.transfers.0.location', null);

        $this->assertDatabaseHas('shift_transaction_transfers', [
            'transaction_id' => $response->json('data.id'),
            'shift_type_id' => null,
            'location' => null,
        ]);
    }

    private function signIn(string $token): void
    {
        $this->getJson('/api/v1/me', $this->auth($token))->assertOk();
    }

    private function auth(string $token): array
    {
        return ['Authorization' => 'Bearer '.$token];
    }

    private function giveUp(): array
    {
        return [
            'mode' => 'personal', 'type' => 'give_up',
            'participants' => [
                ['account_subject' => 'google-alice', 'employee_id' => 'A', 'role' => 'requester'],
                ['account_subject' => 'google-bob', 'employee_id' => 'B', 'role' => 'recipient'],
            ],
            'transfers' => [[
                'id' => 'transfer-1', 'shift_id' => 'shift-1',
                'from_employee_id' => 'A', 'to_employee_id' => 'B',
                'shift_code' => 'morning', 'starts_at' => now()->subDay()->toIso8601String(),
                'ends_at' => now()->addHour()->toIso8601String(), 'purpose' => 'give_up',
            ]],
        ];
    }
}
