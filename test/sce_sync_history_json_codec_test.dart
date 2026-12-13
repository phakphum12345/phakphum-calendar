import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/history/domain/sync_history_entry.dart';
import 'package:phakphum_calendar/features/history/infrastructure/sync_history_json_codec.dart';

void main() {
  test('round-trips history entries', () {
    const codec = SyncHistoryJsonCodec();
    final source = [
      SyncHistoryEntry(
        id: 'h1',
        startedAt: DateTime(2026, 7, 22),
        status: SyncHistoryStatus.partialSuccess,
        inserted: 1,
        updated: 2,
        deleted: 3,
        failed: 1,
        pending: 2,
        operations: const [
          SyncHistoryOperation(
            type: 'insert',
            referenceId: 'sync-1',
            success: true,
            providerEventId: 'event-1',
            attempts: 1,
            readBackVerified: true,
            readBackEventId: 'event-1',
          ),
        ],
      ),
    ];
    final decoded = codec.decodeList(codec.encodeList(source));
    expect(decoded.single.id, 'h1');
    expect(decoded.single.failed, 1);
    expect(decoded.single.pending, 2);
    expect(decoded.single.operations.single.referenceId, 'sync-1');
    expect(decoded.single.operations.single.providerEventId, 'event-1');
    expect(decoded.single.operations.single.readBackVerified, isTrue);
    expect(decoded.single.operations.single.readBackEventId, 'event-1');
  });

  test('older history records without pending count decode as zero', () {
    const codec = SyncHistoryJsonCodec();
    final decoded = codec.decodeList(
      '[{"id":"legacy","startedAt":"2026-07-22T00:00:00.000",'
      '"status":"success","inserted":1,"updated":0,"deleted":0,"failed":0}]',
    );
    expect(decoded.single.pending, 0);
    expect(decoded.single.operations, isEmpty);
  });
}
