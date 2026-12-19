import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_deleter.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_writer.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_tombstone_writer.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_collection_reader.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_revision_source.dart';
import 'package:phakphum_calendar/features/schedule/data/schedule_workspace_backup_service.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';

import 'support/canonical_schedule_fixture.dart';
import 'support/in_memory_schedule_store.dart';

void main() {
  group('ScheduleWorkspaceBackupCodec', () {
    const codec = ScheduleWorkspaceBackupCodec();

    test('round-trips live schedules and deletion tombstones', () {
      final exportedAt = DateTime.utc(2026, 12, 19, 12);
      final source = codec.encode(
        exportedAtUtc: exportedAt,
        entries: [
          ScheduleCollectionEntry(
            id: 'schedule-b',
            revision: 'v3:source-b',
            isDeleted: false,
            schedule: canonicalScheduleFixture(
              id: 'schedule-b',
              name: 'Second roster',
            ),
          ),
          const ScheduleCollectionEntry(
            id: 'schedule-a',
            revision: 'v4:deleted',
            isDeleted: true,
            deletedFromRevision: 'v3:source-a',
          ),
        ],
      );

      final artifact = codec.decode(source);

      expect(artifact.exportedAtUtc, exportedAt);
      expect(artifact.entries, hasLength(2));
      expect(artifact.entries.first.id, 'schedule-a');
      expect(artifact.entries.first.isDeleted, isTrue);
      expect(artifact.entries.first.deletedFromRevision, 'v3:source-a');
      expect(artifact.entries.last.id, 'schedule-b');
      expect(artifact.entries.last.schedule!.name, 'Second roster');
      expect(artifact.fingerprint, hasLength(64));
    });

    test('rejects duplicate identities and mismatched record fingerprints', () {
      final schedule = canonicalScheduleFixture(id: 'schedule-a');
      expect(
        () => codec.encode(
          exportedAtUtc: DateTime.utc(2026, 12, 19),
          entries: [
            ScheduleCollectionEntry(
              id: schedule.id,
              revision: 'v1:one',
              isDeleted: false,
              schedule: schedule,
            ),
            ScheduleCollectionEntry(
              id: schedule.id,
              revision: 'v2:duplicate',
              isDeleted: false,
              schedule: schedule,
            ),
          ],
        ),
        throwsA(isA<FormatException>()),
      );

      final encoded = codec.encode(
        exportedAtUtc: DateTime.utc(2026, 12, 19),
        entries: [
          ScheduleCollectionEntry(
            id: schedule.id,
            revision: 'v1:source',
            isDeleted: false,
            schedule: schedule,
          ),
        ],
      );
      final root = jsonDecode(encoded) as Map<String, dynamic>;
      final record = (root['records'] as List).single as Map<String, dynamic>;
      record['source_revision'] = 'tampered-revision';

      expect(
        () => codec.decode(jsonEncode(root)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('fingerprint'),
          ),
        ),
      );
    });

    test('rejects unknown manifest fields instead of silently discarding them', () {
      final schedule = canonicalScheduleFixture(id: 'schedule-a');
      final encoded = codec.encode(
        exportedAtUtc: DateTime.utc(2026, 12, 19),
        entries: [
          ScheduleCollectionEntry(
            id: schedule.id,
            revision: 'v1:source',
            isDeleted: false,
            schedule: schedule,
          ),
        ],
      );
      final root = jsonDecode(encoded) as Map<String, dynamic>;
      root['future_restore_policy'] = 'overwrite';
      expect(
        () => codec.decode(jsonEncode(root)),
        throwsA(isA<FormatException>()),
      );

      root.remove('future_restore_policy');
      final record = (root['records'] as List).single as Map<String, dynamic>;
      record['unknown_state'] = 'ignored';
      expect(
        () => codec.decode(jsonEncode(root)),
        throwsA(isA<FormatException>()),
      );
    });

    test('fails closed when a tombstone has no source deletion revision', () {
      expect(
        () => codec.encode(
          exportedAtUtc: DateTime.utc(2026, 12, 19),
          entries: const [
            ScheduleCollectionEntry(
              id: 'deleted-schedule',
              revision: 'v2:deleted',
              isDeleted: true,
            ),
          ],
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('ScheduleWorkspaceBackupService', () {
    test('exports every local Schedule and tombstone in sorted order', () async {
      final store = InMemoryScheduleKeyValueStore();
      final repository = SharedPreferencesScheduleRepository(store: store);
      await _saveNew(
        repository,
        canonicalScheduleFixture(id: 'schedule-z', name: 'Z roster'),
      );
      await _saveNew(
        repository,
        canonicalScheduleFixture(id: 'schedule-a', name: 'A roster'),
      );
      await _deleteSchedule(repository, 'schedule-deleted');

      final result = await ScheduleWorkspaceBackupService(
        repository: repository,
      ).exportWorkspace(exportedAtUtc: DateTime.utc(2026, 12, 19));

      expect(result, isA<Success<String>>());
      final artifact = const ScheduleWorkspaceBackupCodec().decode(
        (result as Success<String>).value,
      );
      expect(
        artifact.entries.map((entry) => entry.id).toList(),
        ['schedule-a', 'schedule-deleted', 'schedule-z'],
      );
      expect(
        artifact.entries.singleWhere((entry) => entry.id == 'schedule-deleted').isDeleted,
        isTrue,
      );
      expect(
        artifact.entries.where((entry) => !entry.isDeleted),
        hasLength(2),
      );
    });

    test('retries export when a Schedule changes between collection reads', () async {
      final store = InMemoryScheduleKeyValueStore();
      final repository = _ChangingAfterFirstCollectionReadRepository(
        store: store,
      );
      await _saveNew(
        repository,
        canonicalScheduleFixture(id: 'schedule-changing', name: 'Original roster'),
      );

      final result = await ScheduleWorkspaceBackupService(
        repository: repository,
      ).exportWorkspace(exportedAtUtc: DateTime.utc(2026, 12, 19));

      expect(result, isA<Success<String>>());
      expect(repository.readCount, 4);
      final artifact = const ScheduleWorkspaceBackupCodec().decode(
        (result as Success<String>).value,
      );
      expect(
        artifact.entries.single.schedule!.name,
        'Original roster',
      );
      expect(
        artifact.entries.single.sourceRevision,
        (repository as ScheduleRevisionSource)
            .currentRevisionFor('schedule-changing'),
      );
    });

    test('does not treat a different existing tombstone as an idempotent retry', () async {
      final repository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await repository.findById('deleted-id');
      final absentRevision =
          (repository as ScheduleRevisionSource)
              .revisionForAbsentSchedule('deleted-id')!;
      final writer = repository as ConditionalScheduleTombstoneWriter;

      final first = await writer.writeTombstoneIfAbsent(
        scheduleId: 'deleted-id',
        expectedAbsentRevision: absentRevision,
        deletedFromRevision: 'source-delete-a',
      );
      expect(first, isA<Success<void>>());

      final conflictingRetry = await writer.writeTombstoneIfAbsent(
        scheduleId: 'deleted-id',
        expectedAbsentRevision: absentRevision,
        deletedFromRevision: 'source-delete-b',
      );
      expect(conflictingRetry, isA<ValidationFailure<void>>());
      expect(
        (repository as ScheduleRevisionSource)
            .currentRevisionFor('deleted-id'),
        isNotNull,
      );
    });

    test('previews, confirms, restores and read-back verifies the whole workspace', () async {
      final source = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _saveNew(
        source,
        canonicalScheduleFixture(id: 'schedule-one', name: 'One'),
      );
      await _saveNew(
        source,
        canonicalScheduleFixture(id: 'schedule-two', name: 'Two'),
      );
      await _deleteSchedule(source, 'schedule-retired');
      final encoded = (await ScheduleWorkspaceBackupService(
        repository: source,
      ).exportWorkspace(exportedAtUtc: DateTime.utc(2026, 12, 19))
          as Success<String>)
          .value;

      final destination = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = ScheduleWorkspaceBackupService(repository: destination);
      final prepared = await service.prepareRestorePreview(encoded);
      expect(prepared, isA<Success<ScheduleWorkspaceRestorePreview>>());
      final preview =
          (prepared as Success<ScheduleWorkspaceRestorePreview>).value;
      expect(preview.canRestore, isTrue);
      expect(preview.restorableCount, 3);

      final cancelled = await service.restoreFromPreview(
        preview,
        confirmed: false,
      );
      expect(cancelled, isA<ValidationFailure<ScheduleWorkspaceRestoreReport>>());
      expect(
        ((await destination.findById('schedule-one'))
                as Success<Schedule?>)
            .value,
        isNull,
      );

      final restored = await service.restoreFromPreview(
        preview,
        confirmed: true,
      );
      expect(restored, isA<Success<ScheduleWorkspaceRestoreReport>>());
      final report =
          (restored as Success<ScheduleWorkspaceRestoreReport>).value;
      expect(report.isComplete, isTrue);
      expect(
        report.items.map((item) => item.outcome).toSet(),
        {
          ScheduleWorkspaceRestoreOutcome.restored,
          ScheduleWorkspaceRestoreOutcome.tombstoneRestored,
        },
      );

      for (final id in ['schedule-one', 'schedule-two']) {
        final readBack = await destination.findById(id);
        expect(readBack, isA<Success<Schedule?>>());
        expect((readBack as Success<Schedule?>).value, isNotNull);
      }
      final tombstone = await destination.findById('schedule-retired');
      expect((tombstone as Success<Schedule?>).value, isNull);
      expect(
        (destination as ScheduleRevisionSource)
            .revisionForAbsentSchedule('schedule-retired'),
        isNull,
      );
      expect(
        (destination as ScheduleRevisionSource)
            .currentRevisionFor('schedule-retired'),
        isNotNull,
      );
      final restoredEntries =
          (await (destination as ScheduleCollectionReader).readAll()
                  as Success<List<ScheduleCollectionEntry>>)
              .value;
      final restoredTombstone = restoredEntries.singleWhere(
        (entry) => entry.id == 'schedule-retired',
      );
      final sourceTombstone = const ScheduleWorkspaceBackupCodec()
          .decode(encoded)
          .entries
          .singleWhere((entry) => entry.id == 'schedule-retired');
      expect(restoredTombstone.isDeleted, isTrue);
      expect(
        restoredTombstone.deletedFromRevision,
        sourceTombstone.deletedFromRevision,
      );
      expect(
        restoredTombstone.revision,
        (destination as ScheduleRevisionSource)
            .currentRevisionFor('schedule-retired'),
      );

      final retryPreview =
          (await service.prepareRestorePreview(encoded)
                  as Success<ScheduleWorkspaceRestorePreview>)
              .value;
      final retired = retryPreview.items.singleWhere(
        (item) => item.scheduleId == 'schedule-retired',
      );
      expect(retired.status, ScheduleWorkspaceRestoreStatus.alreadyDeleted);
      final retry = await service.restoreFromPreview(
        retryPreview,
        confirmed: true,
      );
      final retryReport =
          (retry as Success<ScheduleWorkspaceRestoreReport>).value;
      expect(retryReport.isComplete, isTrue);
      expect(
        retryReport.items.singleWhere((item) => item.scheduleId == 'schedule-retired').outcome,
        ScheduleWorkspaceRestoreOutcome.alreadyDeleted,
      );
    });

    test('retries are idempotent and never overwrite existing schedules', () async {
      final source = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final sourceSchedule =
          canonicalScheduleFixture(id: 'same-id', name: 'Source copy');
      await _saveNew(source, sourceSchedule);
      final encoded = (await ScheduleWorkspaceBackupService(
        repository: source,
      ).exportWorkspace() as Success<String>)
          .value;

      final destination = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = ScheduleWorkspaceBackupService(repository: destination);
      final preview = (await service.prepareRestorePreview(encoded)
              as Success<ScheduleWorkspaceRestorePreview>)
          .value;
      final first = await service.restoreFromPreview(preview, confirmed: true);
      expect(
        (first as Success<ScheduleWorkspaceRestoreReport>).value.isComplete,
        isTrue,
      );

      final refreshedPreview =
          (await service.prepareRestorePreview(encoded)
                  as Success<ScheduleWorkspaceRestorePreview>)
              .value;
      expect(
        refreshedPreview.items.single.status,
        ScheduleWorkspaceRestoreStatus.alreadyRestored,
      );
      final retried = await service.restoreFromPreview(
        refreshedPreview,
        confirmed: true,
      );
      final retryReport =
          (retried as Success<ScheduleWorkspaceRestoreReport>).value;
      expect(retryReport.isComplete, isTrue);
      expect(
        retryReport.items.single.outcome,
        ScheduleWorkspaceRestoreOutcome.alreadyRestored,
      );

      final existingStore = InMemoryScheduleKeyValueStore();
      final existingDestination =
          SharedPreferencesScheduleRepository(store: existingStore);
      await _saveNew(
        existingDestination,
        canonicalScheduleFixture(id: 'same-id', name: 'Keep destination'),
      );
      final conflictService = ScheduleWorkspaceBackupService(
        repository: existingDestination,
      );
      final conflictPreview =
          (await conflictService.prepareRestorePreview(encoded)
                  as Success<ScheduleWorkspaceRestorePreview>)
              .value;
      expect(conflictPreview.canRestore, isFalse);
      final conflict = await conflictService.restoreFromPreview(
        conflictPreview,
        confirmed: true,
      );
      expect(
        conflict,
        isA<ValidationFailure<ScheduleWorkspaceRestoreReport>>(),
      );
      final kept = await existingDestination.findById('same-id');
      expect((kept as Success<Schedule?>).value!.name, 'Keep destination');
    });

    test('detects a destination revision change after the preview', () async {
      final source = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _saveNew(
        source,
        canonicalScheduleFixture(id: 'same-id', name: 'Backup'),
      );
      final encoded = (await ScheduleWorkspaceBackupService(
        repository: source,
      ).exportWorkspace() as Success<String>)
          .value;

      final destination = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = ScheduleWorkspaceBackupService(repository: destination);
      final preview =
          (await service.prepareRestorePreview(encoded)
                  as Success<ScheduleWorkspaceRestorePreview>)
              .value;
      await _saveNew(
        destination,
        canonicalScheduleFixture(id: 'same-id', name: 'Created later'),
      );

      final result = await service.restoreFromPreview(
        preview,
        confirmed: true,
      );
      final report =
          (result as Success<ScheduleWorkspaceRestoreReport>).value;
      expect(
        report.items.single.outcome,
        ScheduleWorkspaceRestoreOutcome.conflict,
      );
      final current = await destination.findById('same-id');
      expect((current as Success<Schedule?>).value!.name, 'Created later');
    });

    test('rejects a different existing deletion tombstone during preview', () async {
      final source = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _deleteSchedule(source, 'retired-id');
      final encoded = (await ScheduleWorkspaceBackupService(
        repository: source,
      ).exportWorkspace() as Success<String>).value;

      final destination = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _saveNew(
        destination,
        canonicalScheduleFixture(id: 'retired-id', name: 'Different roster'),
      );
      final loaded = await destination.findById('retired-id');
      final schedule = (loaded as Success<Schedule?>).value!;
      final revision =
          (destination as ScheduleRevisionSource).revisionForSnapshot(schedule)!;
      final deleted = await (destination as ConditionalScheduleDeleter)
          .deleteIfRevision(schedule.id, revision);
      expect(deleted, isA<Success<void>>());

      final preview = await ScheduleWorkspaceBackupService(
        repository: destination,
      ).prepareRestorePreview(encoded);
      final value = (preview as Success<ScheduleWorkspaceRestorePreview>).value;
      expect(value.canRestore, isFalse);
      expect(
        value.items.single.status,
        ScheduleWorkspaceRestoreStatus.destinationDeleted,
      );
    });

    test('reports read-back mismatch when an imported tombstone differs', () async {
      final source = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _deleteSchedule(source, 'retired-id');
      final encoded = (await ScheduleWorkspaceBackupService(
        repository: source,
      ).exportWorkspace() as Success<String>).value;

      final destination = _TamperedTombstoneReadBackRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = ScheduleWorkspaceBackupService(repository: destination);
      final preview = (await service.prepareRestorePreview(encoded)
              as Success<ScheduleWorkspaceRestorePreview>)
          .value;
      final restored = await service.restoreFromPreview(
        preview,
        confirmed: true,
      );
      final report =
          (restored as Success<ScheduleWorkspaceRestoreReport>).value;
      expect(report.isComplete, isFalse);
      expect(
        report.items.single.outcome,
        ScheduleWorkspaceRestoreOutcome.readBackMismatch,
      );
    });

    test('does not export when the store cannot enumerate durable keys', () async {
      final repository = SharedPreferencesScheduleRepository(
        store: _NonEnumerableScheduleKeyValueStore(),
      );

      final result = await ScheduleWorkspaceBackupService(
        repository: repository,
      ).exportWorkspace();

      expect(result, isA<PersistenceFailure<String>>());
    });
  });
}

Future<void> _saveNew(
  SharedPreferencesScheduleRepository repository,
  Schedule schedule,
) async {
  await repository.findById(schedule.id);
  final absentRevision =
      (repository as ScheduleRevisionSource).revisionForAbsentSchedule(
    schedule.id,
  );
  expect(absentRevision, isNotNull);
  final saved = await (repository as ConditionalScheduleWriter).saveIfRevision(
    schedule,
    absentRevision!,
  );
  expect(saved, isA<Success<Schedule>>());
}

Future<void> _deleteSchedule(
  SharedPreferencesScheduleRepository repository,
  String id,
) async {
  await _saveNew(
    repository,
    canonicalScheduleFixture(id: id, name: 'Retired roster'),
  );
  final loaded = await repository.findById(id);
  final schedule = (loaded as Success<Schedule?>).value!;
  final revision =
      (repository as ScheduleRevisionSource).revisionForSnapshot(schedule)!;
  final deleted = await (repository as ConditionalScheduleDeleter)
      .deleteIfRevision(id, revision);
  expect(deleted, isA<Success<void>>());
}

class _NonEnumerableScheduleKeyValueStore implements ScheduleKeyValueStore {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> remove(String key) async {}

  @override
  Future<void> setString(String key, String value) async {}
}
class _TamperedTombstoneReadBackRepository
    extends SharedPreferencesScheduleRepository {
  _TamperedTombstoneReadBackRepository({required super.store});

  @override
  Future<Result<List<ScheduleCollectionEntry>>> readAll() async {
    final result = await super.readAll();
    if (result is Failure<List<ScheduleCollectionEntry>>) return result;
    final entries = (result as Success<List<ScheduleCollectionEntry>>).value;
    return Success(
      List.unmodifiable(
        entries.map(
          (entry) => entry.isDeleted
              ? ScheduleCollectionEntry(
                  id: entry.id,
                  revision: entry.revision,
                  isDeleted: true,
                  deletedFromRevision: 'tampered-read-back-revision',
                )
              : entry,
        ),
      ),
    );
  }
}
class _ChangingAfterFirstCollectionReadRepository
    extends SharedPreferencesScheduleRepository {
  _ChangingAfterFirstCollectionReadRepository({required super.store});

  int readCount = 0;

  @override
  Future<Result<List<ScheduleCollectionEntry>>> readAll() async {
    final result = await super.readAll();
    readCount++;
    if (readCount == 1 &&
        result is Success<List<ScheduleCollectionEntry>>) {
      final entry = result.value.single;
      await (this as ConditionalScheduleWriter).saveIfRevision(
        entry.schedule!,
        entry.revision,
      );
    }
    return result;
  }
}
