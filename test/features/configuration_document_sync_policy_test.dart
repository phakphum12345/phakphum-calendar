import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_sync_policy.dart';

void main() {
  const policy = ConfigurationDocumentSyncPolicy();

  group('ConfigurationDocumentSyncPolicy.reconcile', () {
    test('returns empty without writing when both snapshots are absent', () {
      final result = policy.reconcile(
        localPayload: null,
        remotePayload: null,
        remoteVersion: 0,
        lastConfirmedRemoteVersion: 0,
        lastConfirmedRemoteDigest: null,
        hasPendingLocalChanges: false,
      );
      expect(result.action, ConfigurationReconciliationAction.useEmpty);
    });

    test('stages local data for explicit migration when server is empty', () {
      final result = policy.reconcile(
        localPayload: {'templates': ['morning']},
        remotePayload: null,
        remoteVersion: 0,
        lastConfirmedRemoteVersion: 0,
        lastConfirmedRemoteDigest: null,
        hasPendingLocalChanges: false,
      );
      expect(
        result.action,
        ConfigurationReconciliationAction.stageFirstMigration,
      );
      expect(result.localDigest, isNotNull);
    });

    test('adopts a populated remote snapshot when local cache is empty', () {
      final result = policy.reconcile(
        localPayload: null,
        remotePayload: {'templates': ['night']},
        remoteVersion: 3,
        lastConfirmedRemoteVersion: 0,
        lastConfirmedRemoteDigest: null,
        hasPendingLocalChanges: false,
      );
      expect(result.action, ConfigurationReconciliationAction.adoptRemote);
    });

    test('refreshes cache when local matches prior server digest', () {
      final payload = <String, Object?>{'a': 1, 'b': [2, 3]};
      final result = policy.reconcile(
        localPayload: payload,
        remotePayload: {'a': 1, 'b': [2, 4]},
        remoteVersion: 2,
        lastConfirmedRemoteVersion: 1,
        lastConfirmedRemoteDigest: policy.digest(payload),
        hasPendingLocalChanges: false,
      );
      expect(result.action, ConfigurationReconciliationAction.refreshRemote);
    });

    test('canonical digest ignores map key insertion order', () {
      expect(
        policy.digest({'z': 1, 'a': {'y': 2, 'b': 3}}),
        policy.digest({'a': {'b': 3, 'y': 2}, 'z': 1}),
      );
    });

    test('keeps pending local edits if remote is unchanged', () {
      final confirmed = <String, Object?>{'items': ['a']};
      final result = policy.reconcile(
        localPayload: {'items': ['a', 'local-edit']},
        remotePayload: confirmed,
        remoteVersion: 4,
        lastConfirmedRemoteVersion: 4,
        lastConfirmedRemoteDigest: policy.digest(confirmed),
        hasPendingLocalChanges: true,
      );
      expect(
        result.action,
        ConfigurationReconciliationAction.keepLocalPending,
      );
    });

    test('conflicts when local pending edits meet a newer remote version', () {
      final confirmed = <String, Object?>{'items': ['a']};
      final result = policy.reconcile(
        localPayload: {'items': ['local']},
        remotePayload: {'items': ['remote']},
        remoteVersion: 5,
        lastConfirmedRemoteVersion: 4,
        lastConfirmedRemoteDigest: policy.digest(confirmed),
        hasPendingLocalChanges: true,
      );
      expect(result.action, ConfigurationReconciliationAction.conflict);
    });

    test('keeps local changes pending when remote still matches baseline', () {
      final confirmed = <String, Object?>{'items': ['a']};
      final result = policy.reconcile(
        localPayload: {'items': ['a', 'local']},
        remotePayload: confirmed,
        remoteVersion: 4,
        lastConfirmedRemoteVersion: 4,
        lastConfirmedRemoteDigest: policy.digest(confirmed),
        hasPendingLocalChanges: false,
      );
      expect(
        result.action,
        ConfigurationReconciliationAction.keepLocalPending,
      );
    });

    test('conflicts when both sides changed from the baseline', () {
      final confirmed = <String, Object?>{'items': ['a']};
      final result = policy.reconcile(
        localPayload: {'items': ['local']},
        remotePayload: {'items': ['remote']},
        remoteVersion: 5,
        lastConfirmedRemoteVersion: 4,
        lastConfirmedRemoteDigest: policy.digest(confirmed),
        hasPendingLocalChanges: false,
      );
      expect(result.action, ConfigurationReconciliationAction.conflict);
    });

    test('rejects negative versions', () {
      expect(
        () => policy.reconcile(
          localPayload: null,
          remotePayload: null,
          remoteVersion: -1,
          lastConfirmedRemoteVersion: 0,
          lastConfirmedRemoteDigest: null,
          hasPendingLocalChanges: false,
        ),
        throwsArgumentError,
      );
    });
  });

  group('explicitFirstMigration', () {
    test('requires explicit approval', () {
      expect(
        () => policy.explicitFirstMigration(
          localPayload: {'templates': ['a']},
          remoteVersion: 0,
          explicitlyApproved: false,
        ),
        throwsStateError,
      );
    });

    test('requires remote version zero', () {
      expect(
        () => policy.explicitFirstMigration(
          localPayload: {'templates': ['a']},
          remoteVersion: 1,
          explicitlyApproved: true,
        ),
        throwsStateError,
      );
    });

    test('returns a defensive copy after explicit approval', () {
      final source = <String, Object?>{'templates': ['a']};
      final migrated = policy.explicitFirstMigration(
        localPayload: source,
        remoteVersion: 0,
        explicitlyApproved: true,
      );
      (source['templates'] as List<String>).add('later');
      expect(migrated['templates'], ['a']);
    });

    test('rejects an empty local payload', () {
      expect(
        () => policy.explicitFirstMigration(
          localPayload: const {},
          remoteVersion: 0,
          explicitlyApproved: true,
        ),
        throwsStateError,
      );
    });
  });
}
