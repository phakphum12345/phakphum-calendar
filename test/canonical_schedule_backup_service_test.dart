import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_deleter.dart';
import 'package:phakphum_calendar/domain/repositories/conditional_schedule_writer.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_revision_source.dart';
import 'package:phakphum_calendar/features/schedule/data/canonical_schedule_backup_service.dart';
import 'package:phakphum_calendar/features/schedule/data/canonical_schedule_backup_restore_preview_service.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';

import 'support/canonical_schedule_fixture.dart';
import 'support/in_memory_schedule_store.dart';

void main() {
  group('CanonicalScheduleBackupArtifactCodec', () {
    const codec = CanonicalScheduleBackupArtifactCodec();

    test('round-trips a complete canonical Schedule and source metadata', () {
      final schedule = canonicalScheduleFixture();
      final exportedAt = DateTime.utc(2026, 12, 2, 10, 30);
      final encoded = codec.encode(
        schedule: schedule,
        sourceRevision: 'v7:${List.filled(64, 'a').join()}',
        exportedAtUtc: exportedAt,
      );

      final artifact = codec.decode(encoded);

      expect(
        canonicalScheduleValues(artifact.schedule),
        canonicalScheduleValues(schedule),
      );
      expect(artifact.sourceRevision, 'v7:${List.filled(64, 'a').join()}');
      expect(artifact.exportedAtUtc, exportedAt);
      expect(artifact.fingerprint, hasLength(64));
    });

    test('rejects a changed payload whose SHA-256 fingerprint is stale', () {
      final encoded = codec.encode(
        schedule: canonicalScheduleFixture(),
        sourceRevision: 'v1:${List.filled(64, 'b').join()}',
        exportedAtUtc: DateTime.utc(2026, 12, 2),
      );
      final root = jsonDecode(encoded) as Map<String, dynamic>;
      final payload = root['payload'] as Map<String, dynamic>;
      final schedule = payload['schedule'] as Map<String, dynamic>;
      schedule['name'] = 'Tampered roster';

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

    test('rejects a Schedule identity that differs from source metadata', () {
      final root = jsonDecode(
        codec.encode(
          schedule: canonicalScheduleFixture(),
          sourceRevision: 'v1:${List.filled(64, 'c').join()}',
          exportedAtUtc: DateTime.utc(2026, 12, 2),
        ),
      ) as Map<String, dynamic>;
      final source = root['source'] as Map<String, dynamic>;
      source['schedule_id'] = 'another-schedule';

      expect(
        () => codec.decode(jsonEncode(root)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unsupported artifact versions', () {
      final root = jsonDecode(
        codec.encode(
          schedule: canonicalScheduleFixture(),
          sourceRevision: 'v1:${List.filled(64, 'd').join()}',
          exportedAtUtc: DateTime.utc(2026, 12, 2),
        ),
      ) as Map<String, dynamic>;
      root['version'] = 99;

      expect(
        () => codec.decode(jsonEncode(root)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects malformed JSON', () {
      expect(() => codec.decode('{malformed'), throwsA(isA<FormatException>()));
    });
  });

  group('CanonicalScheduleBackupService', () {
    test('prepares a read-only restore preview and requires explicit confirmation', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final schedule = canonicalScheduleFixture(name: 'Preview source');
      await _saveNew(sourceRepository, schedule);
      final backup = await CanonicalScheduleBackupRestorePreviewService(
        repository: sourceRepository,
      ).exportPersistedSchedule(schedule.id);
      final encoded = (backup as Success<String>).value;

      final destinationRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = CanonicalScheduleBackupRestorePreviewService(
        repository: destinationRepository,
      );
      final prepared = await service.prepareRestorePreview(encoded);

      expect(
        prepared,
        isA<Success<CanonicalScheduleBackupRestorePreview>>(),
      );
      final preview =
          (prepared as Success<CanonicalScheduleBackupRestorePreview>).value;
      expect(preview.scheduleId, schedule.id);
      expect(preview.scheduleName, 'Preview source');
      expect(preview.sourceRevision, startsWith('v1:'));
      expect(preview.fingerprint, hasLength(64));
      expect(preview.status, CanonicalScheduleBackupRestoreStatus.ready);
      expect(preview.canRestore, isTrue);
      expect(preview.destinationRevision, startsWith('absent:'));

      final beforeConfirmation = await destinationRepository.findById(
        schedule.id,
      );
      expect((beforeConfirmation as Success<Schedule?>).value, isNull);

      final cancelled = await service.restoreFromPreview(
        preview,
        confirmed: false,
      );
      expect(cancelled, isA<ValidationFailure<Schedule>>());
      final afterCancellation = await destinationRepository.findById(
        schedule.id,
      );
      expect((afterCancellation as Success<Schedule?>).value, isNull);

      final restored = await service.restoreFromPreview(
        preview,
        confirmed: true,
      );
      expect(restored, isA<Success<Schedule>>());
      final readBack = await destinationRepository.findById(schedule.id);
      expect(
        canonicalScheduleValues(
          (readBack as Success<Schedule?>).value!,
        ),
        canonicalScheduleValues(schedule),
      );
    });

    test('does not restore from a preview after the destination changes', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final schedule = canonicalScheduleFixture(name: 'Preview source');
      await _saveNew(sourceRepository, schedule);
      final backup = await CanonicalScheduleBackupRestorePreviewService(
        repository: sourceRepository,
      ).exportPersistedSchedule(schedule.id);
      final encoded = (backup as Success<String>).value;

      final destinationRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = CanonicalScheduleBackupRestorePreviewService(
        repository: destinationRepository,
      );
      final prepared = await service.prepareRestorePreview(encoded);
      final preview =
          (prepared as Success<CanonicalScheduleBackupRestorePreview>).value;

      await _saveNew(
        destinationRepository,
        canonicalScheduleFixture(
          id: schedule.id,
          name: 'Created after preview',
        ),
      );
      final restored = await service.restoreFromPreview(
        preview,
        confirmed: true,
      );
      expect(restored, isA<ValidationFailure<Schedule>>());

      final loaded = await destinationRepository.findById(schedule.id);
      expect(
        (loaded as Success<Schedule?>).value!.name,
        'Created after preview',
      );
    });

    test('preview reports existing destinations and deletion tombstones', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final schedule = canonicalScheduleFixture(name: 'Backup source');
      await _saveNew(sourceRepository, schedule);
      final backup = await CanonicalScheduleBackupRestorePreviewService(
        repository: sourceRepository,
      ).exportPersistedSchedule(schedule.id);
      final encoded = (backup as Success<String>).value;

      final existingRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _saveNew(
        existingRepository,
        canonicalScheduleFixture(
          id: schedule.id,
          name: 'Existing destination',
        ),
      );
      final existingPreview = await CanonicalScheduleBackupRestorePreviewService(
        repository: existingRepository,
      ).prepareRestorePreview(encoded);
      final existing =
          (existingPreview as Success<CanonicalScheduleBackupRestorePreview>)
              .value;
      expect(
        existing.status,
        CanonicalScheduleBackupRestoreStatus.destinationExists,
      );
      expect(existing.canRestore, isFalse);

      final deletedRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _saveNew(deletedRepository, schedule);
      final live = await deletedRepository.findById(schedule.id);
      final liveSchedule = (live as Success<Schedule?>).value!;
      final liveRevision =
          (deletedRepository as ScheduleRevisionSource)
              .revisionForSnapshot(liveSchedule)!;
      final deleted = await (deletedRepository as ConditionalScheduleDeleter)
          .deleteIfRevision(schedule.id, liveRevision);
      expect(deleted, isA<Success<void>>());

      final deletedPreview = await CanonicalScheduleBackupRestorePreviewService(
        repository: deletedRepository,
      ).prepareRestorePreview(encoded);
      final tombstone =
          (deletedPreview as Success<CanonicalScheduleBackupRestorePreview>)
              .value;
      expect(
        tombstone.status,
        CanonicalScheduleBackupRestoreStatus.destinationDeleted,
      );
      expect(tombstone.canRestore, isFalse);
      final blocked = await CanonicalScheduleBackupRestorePreviewService(
        repository: deletedRepository,
      ).restoreFromPreview(tombstone, confirmed: true);
      expect(blocked, isA<ValidationFailure<Schedule>>());
    });

    test('exports the exact persisted snapshot with its source revision', () async {
      final repository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final persisted = canonicalScheduleFixture(name: 'Persisted source');
      await _saveNew(repository, persisted);
      final service = CanonicalScheduleBackupRestorePreviewService(repository: repository);

      final result = await service.exportPersistedSchedule(
        persisted.id,
        exportedAtUtc: DateTime.utc(2026, 12, 2),
      );

      expect(result, isA<Success<String>>());
      final artifact = const CanonicalScheduleBackupArtifactCodec().decode(
        (result as Success<String>).value,
      );
      expect(
        canonicalScheduleValues(artifact.schedule),
        canonicalScheduleValues(persisted),
      );
      expect(artifact.sourceRevision, startsWith('v1:'));
    });

    test('does not export an absent or deleted Schedule as a live backup', () async {
      final repository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final service = CanonicalScheduleBackupRestorePreviewService(repository: repository);

      final result = await service.exportPersistedSchedule('missing-schedule');

      expect(result, isA<ValidationFailure<String>>());
    });

    test('restores into an absent destination and verifies the read-back', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final schedule = canonicalScheduleFixture(name: 'Portable backup');
      await _saveNew(sourceRepository, schedule);
      final backup = await CanonicalScheduleBackupService(
        repository: sourceRepository,
      ).exportPersistedSchedule(schedule.id);
      final encoded = (backup as Success<String>).value;

      final destinationRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final restored = await CanonicalScheduleBackupService(
        repository: destinationRepository,
      ).restoreOnlyIfAbsent(encoded);

      expect(restored, isA<Success<Schedule>>());
      final loaded = await destinationRepository.findById(schedule.id);
      expect(loaded, isA<Success<Schedule?>>());
      expect(
        canonicalScheduleValues((loaded as Success<Schedule?>).value!),
        canonicalScheduleValues(schedule),
      );
    });

    test('refuses to overwrite an existing destination Schedule', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final backupSchedule = canonicalScheduleFixture(name: 'Backup version');
      await _saveNew(sourceRepository, backupSchedule);
      final backup = await CanonicalScheduleBackupService(
        repository: sourceRepository,
      ).exportPersistedSchedule(backupSchedule.id);
      final encoded = (backup as Success<String>).value;

      final destinationRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final existing = canonicalScheduleFixture(name: 'Existing destination');
      await _saveNew(destinationRepository, existing);

      final restored = await CanonicalScheduleBackupService(
        repository: destinationRepository,
      ).restoreOnlyIfAbsent(encoded);
      final loaded = await destinationRepository.findById(existing.id);

      expect(restored, isA<ValidationFailure<Schedule>>());
      expect(
        (loaded as Success<Schedule?>).value!.name,
        'Existing destination',
      );
    });

    test('refuses to recreate a tombstoned Schedule identity', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final schedule = canonicalScheduleFixture(name: 'Backup');
      await _saveNew(sourceRepository, schedule);
      final backup = await CanonicalScheduleBackupService(
        repository: sourceRepository,
      ).exportPersistedSchedule(schedule.id);
      final encoded = (backup as Success<String>).value;

      final destinationRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      await _saveNew(destinationRepository, schedule);
      final current = await destinationRepository.findById(schedule.id);
      final snapshot = (current as Success<Schedule?>).value!;
      final revisionSource = destinationRepository as ScheduleRevisionSource;
      final liveRevision = revisionSource.revisionForSnapshot(snapshot)!;
      final deleted = await (destinationRepository as ConditionalScheduleDeleter)
          .deleteIfRevision(schedule.id, liveRevision);
      expect(deleted, isA<Success<void>>());

      final restored = await CanonicalScheduleBackupService(
        repository: destinationRepository,
      ).restoreOnlyIfAbsent(encoded);

      expect(restored, isA<ValidationFailure<Schedule>>());
      expect(revisionSource.revisionForAbsentSchedule(schedule.id), isNull);
    });

    test('rejects a tampered artifact before writing to the destination', () async {
      final sourceRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final schedule = canonicalScheduleFixture();
      await _saveNew(sourceRepository, schedule);
      final backup = await CanonicalScheduleBackupService(
        repository: sourceRepository,
      ).exportPersistedSchedule(schedule.id);
      final root = jsonDecode((backup as Success<String>).value)
          as Map<String, dynamic>;
      final payload = root['payload'] as Map<String, dynamic>;
      final schedulePayload = payload['schedule'] as Map<String, dynamic>;
      schedulePayload['name'] = 'Tampered';

      final destinationRepository = SharedPreferencesScheduleRepository(
        store: InMemoryScheduleKeyValueStore(),
      );
      final restored = await CanonicalScheduleBackupService(
        repository: destinationRepository,
      ).restoreOnlyIfAbsent(jsonEncode(root));
      final loaded = await destinationRepository.findById(schedule.id);

      expect(restored, isA<ValidationFailure<Schedule>>());
      expect((loaded as Success<Schedule?>).value, isNull);
    });

    test('requires revision-aware repository capabilities', () async {
      final backupService = CanonicalScheduleBackupService(
        repository: _ReadOnlyScheduleRepository(),
      );

      final exported = await backupService.exportPersistedSchedule('missing');
      final restored = await backupService.restoreOnlyIfAbsent('{}');

      expect(exported, isA<PersistenceFailure<String>>());
      expect(restored, isA<PersistenceFailure<Schedule>>());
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
  )!;
  final result = await (repository as ConditionalScheduleWriter).saveIfRevision(
    schedule,
    absentRevision,
  );
  expect(result, isA<Success<Schedule>>());
}

class _ReadOnlyScheduleRepository implements ScheduleRepository {
  @override
  Future<Result<Schedule?>> findById(String id) async =>
      const Success<Schedule?>(null);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(String scheduleId, DateTime month) async =>
      const Success<ScheduleMonth?>(null);

  @override
  Future<Result<Schedule>> save(Schedule schedule) async => Success(schedule);

  @override
  Future<Result<void>> delete(String id) async => const Success<void>(null);
}
