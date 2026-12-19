import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:phakphum_calendar/core/di/app_dependencies.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/schedule/data/backend_schedule_repository.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/services/google_auth_service.dart';
import 'package:phakphum_calendar/services/local_roster_file_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test(
    'personal import is blocked while the signed-in account Schedule is loading',
    () async {
      const scheduleId = 'legacy-runtime';
      final guestRepository = SharedPreferencesScheduleRepository();
      await guestRepository.findById(scheduleId);
      final absentRevision = guestRepository.revisionForAbsentSchedule(
        scheduleId,
      );
      expect(absentRevision, isNotNull);
      final guestSchedule = Schedule(
        id: scheduleId,
        name: 'Guest schedule',
      );
      final seeded = await guestRepository.saveIfRevision(
        guestSchedule,
        absentRevision!,
      );
      expect(seeded, isA<Success<Schedule>>());

      final auth = _ControllableGoogleAuthService();
      final backend = _DelayedBackendScheduleRepository();
      final localFiles = _CountingLocalRosterSource();
      final dependencies = AppDependencies(
        googleAuthService: auth,
        scheduleRepository: backend,
        localRosterFileService: localFiles,
      );
      final controller = dependencies.createAppController();
      addTearDown(() {
        controller.dispose();
        backend.close();
      });

      await controller.initialize();
      expect(auth.isSignedIn, isFalse);

      backend
        ..delayNextAccountRead = true
        ..nextAccountScheduleName = 'Account schedule';
      auth.signInAs('account-123');
      await backend.accountReadStarted.future.timeout(
        const Duration(seconds: 5),
      );

      await expectLater(
        controller.importLocalRosterFile(personalRoster: true),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('บัญชีปัจจุบันยังโหลดไม่ครบหรือไม่พร้อม'),
          ),
        ),
      );
      expect(localFiles.pickCalls, 0);

      final guestAfterBlockedImport = await guestRepository.findById(
        scheduleId,
      );
      expect(guestAfterBlockedImport, isA<Success<Schedule?>>());
      expect(
        (guestAfterBlockedImport as Success<Schedule?>).value?.name,
        'Guest schedule',
      );

      backend.releaseAccountRead();
      await backend.accountReadFinished.future.timeout(
        const Duration(seconds: 5),
      );
      // Let the controller's identity-loader finally block publish readiness.
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // A subsequent attempt reaches the picker, proving the gate is released
      // only after the new account's Schedule has been loaded.
      await controller.importLocalRosterFile(personalRoster: true);
      expect(localFiles.pickCalls, 1);
      expect(controller.canonicalSchedule.name, 'Account schedule');
    },
  );

  test(
    'personal import stays blocked when the signed-in Schedule cannot be loaded',
    () async {
      const scheduleId = 'legacy-runtime';
      final guestRepository = SharedPreferencesScheduleRepository();
      await guestRepository.findById(scheduleId);
      final absentRevision = guestRepository.revisionForAbsentSchedule(
        scheduleId,
      );
      final guestSchedule = Schedule(
        id: scheduleId,
        name: 'Guest schedule',
      );
      final seeded = await guestRepository.saveIfRevision(
        guestSchedule,
        absentRevision!,
      );
      expect(seeded, isA<Success<Schedule>>());

      final auth = _ControllableGoogleAuthService();
      final backend = _DelayedBackendScheduleRepository();
      final localFiles = _CountingLocalRosterSource();
      final controller = AppDependencies(
        googleAuthService: auth,
        scheduleRepository: backend,
        localRosterFileService: localFiles,
      ).createAppController();
      addTearDown(() {
        controller.dispose();
        backend.close();
      });

      await controller.initialize();
      backend
        ..delayNextAccountRead = true
        ..failAccountRead = true;
      auth.signInAs('account-with-unavailable-schedule');
      await backend.accountReadStarted.future.timeout(
        const Duration(seconds: 5),
      );
      backend.releaseAccountRead();
      await backend.accountReadFinished.future.timeout(
        const Duration(seconds: 5),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(controller.loading, isFalse);
      expect(controller.success, isFalse);
      await expectLater(
        controller.importLocalRosterFile(personalRoster: true),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('ยังโหลดไม่ครบหรือไม่พร้อม'),
          ),
        ),
      );
      expect(localFiles.pickCalls, 0);

      final guestAfterFailedAccountLoad = await guestRepository.findById(
        scheduleId,
      );
      expect(
        (guestAfterFailedAccountLoad as Success<Schedule?>).value?.name,
        'Guest schedule',
      );
    },
  );


  test(
    'cancels a guest file import when identity changes while the picker is open',
    () async {
      const scheduleId = 'legacy-runtime';
      final guestRepository = SharedPreferencesScheduleRepository();
      await guestRepository.findById(scheduleId);
      final absentRevision = guestRepository.revisionForAbsentSchedule(
        scheduleId,
      );
      final guestSchedule = Schedule(
        id: scheduleId,
        name: 'Guest schedule',
      );
      final seeded = await guestRepository.saveIfRevision(
        guestSchedule,
        absentRevision!,
      );
      expect(seeded, isA<Success<Schedule>>());

      final auth = _ControllableGoogleAuthService();
      final backend = _DelayedBackendScheduleRepository();
      final localFiles = _DelayedLocalRosterSource();
      final controller = AppDependencies(
        googleAuthService: auth,
        scheduleRepository: backend,
        localRosterFileService: localFiles,
      ).createAppController();
      addTearDown(() {
        controller.dispose();
        backend.close();
      });

      await controller.initialize();
      final import = controller.importLocalRosterFile(personalRoster: true);
      await localFiles.pickStarted.future.timeout(
        const Duration(seconds: 5),
      );

      backend.delayNextAccountRead = true;
      auth.signInAs('account-after-picker-opened');
      await backend.accountReadStarted.future.timeout(
        const Duration(seconds: 5),
      );
      backend.releaseAccountRead();
      await backend.accountReadFinished.future.timeout(
        const Duration(seconds: 5),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      localFiles.releaseWith(
        const LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [],
        ),
      );
      await import;

      expect(
        controller.status,
        contains('บัญชีเปลี่ยนระหว่างเลือกไฟล์'),
      );
      expect(controller.canonicalSchedule.name, 'Account schedule');
      final guestAfterCancelledImport = await guestRepository.findById(
        scheduleId,
      );
      expect(
        (guestAfterCancelledImport as Success<Schedule?>).value?.name,
        'Guest schedule',
      );
      expect(controller.localSourceLabel, isNull);
    },
  );



  test(
    'retries a failed identity context load without requesting OAuth scopes again',
    () async {
      final auth = _ControllableGoogleAuthService();
      final backend = _DelayedBackendScheduleRepository();
      final controller = AppDependencies(
        googleAuthService: auth,
        scheduleRepository: backend,
      ).createAppController();
      addTearDown(() {
        controller.dispose();
        backend.close();
      });

      await controller.initialize();
      backend
        ..delayNextAccountRead = true
        ..failAccountRead = true;
      auth.signInAs('account-retry');
      await backend.accountReadStarted.future.timeout(
        const Duration(seconds: 5),
      );
      backend.releaseAccountRead();
      await backend.accountReadFinished.future.timeout(
        const Duration(seconds: 5),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.identityContextReady, isFalse);
      expect(controller.identityContextLoading, isFalse);

      backend
        ..failAccountRead = false
        ..nextAccountScheduleName = 'Recovered account schedule';
      await controller.retryIdentityContextLoad();

      expect(controller.identityContextReady, isTrue);
      expect(controller.identityContextLoading, isFalse);
      expect(controller.canonicalSchedule.name, 'Recovered account schedule');
      expect(controller.error, isNull);
    },
  );


  test(
    'discards a delayed Schedule read when a newer account context wins',
    () async {
      final auth = _ControllableGoogleAuthService();
      final backend = _DelayedBackendScheduleRepository();
      final controller = AppDependencies(
        googleAuthService: auth,
        scheduleRepository: backend,
      ).createAppController();
      addTearDown(() {
        controller.dispose();
        backend.close();
      });

      await controller.initialize();
      backend
        ..delayNextAccountRead = true
        ..nextAccountScheduleName = 'Account A schedule';
      auth.signInAs('account-A');
      await backend.accountReadStarted.future.timeout(
        const Duration(seconds: 5),
      );

      backend.nextAccountScheduleName = 'Account B schedule';
      auth.signInAs('account-B');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.canonicalSchedule.name, 'Account B schedule');

      backend.releaseAccountRead();
      await backend.accountReadFinished.future.timeout(
        const Duration(seconds: 5),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.canonicalSchedule.name, 'Account B schedule');
      expect(controller.success, isTrue);
    },
  );

  test(
    'does not write account A Schedule after identity switches to account B during revalidation read',
    () async {
      final auth = _ControllableGoogleAuthService();
      final backend = _DelayedBackendScheduleRepository();
      final controller = AppDependencies(
        googleAuthService: auth,
        scheduleRepository: backend,
      ).createAppController();
      addTearDown(() {
        controller.dispose();
        backend.close();
      });

      await controller.initialize();
      backend.nextAccountScheduleName = 'Account A schedule';
      auth.signInAs('account-A');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.identityContextReady, isTrue);
      expect(controller.canonicalSchedule.name, 'Account A schedule');

      backend
        ..delayNextAccountRead = true
        ..nextAccountScheduleName = 'Account A schedule';
      final pendingWrite = controller.adoptCanonicalSchedule(
        Schedule(id: 'legacy-runtime', name: 'Imported account A schedule'),
      );
      await backend.accountReadStarted.future.timeout(
        const Duration(seconds: 5),
      );

      backend.nextAccountScheduleName = 'Account B schedule';
      auth.signInAs('account-B');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.identityContextReady, isTrue);
      expect(controller.canonicalSchedule.name, 'Account B schedule');

      backend.releaseAccountRead();
      await expectLater(
        pendingWrite,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('authenticated account changed'),
          ),
        ),
      );

      expect(backend.saveIfRevisionCalls, 0);
      expect(controller.canonicalSchedule.name, 'Account B schedule');
    },
  );
}

class _ControllableGoogleAuthService extends GoogleAuthService {
  GoogleSignInAccount? _currentAccount;

  @override
  GoogleSignInAccount? get account => _currentAccount;

  @override
  bool get isSignedIn => _currentAccount != null;

  @override
  Future<void> initialize({String? webClientId}) async {}

  void signInAs(String accountId) {
    _currentAccount = _FakeGoogleAccount(accountId);
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _currentAccount = null;
    notifyListeners();
  }
}

class _FakeGoogleAccount extends Fake implements GoogleSignInAccount {
  _FakeGoogleAccount(this.id);

  @override
  final String id;
}

class _DelayedBackendScheduleRepository extends BackendScheduleRepository {
  _DelayedBackendScheduleRepository()
    : super(
        baseUrl: 'http://127.0.0.1',
        idTokenProvider: () async => 'test-token',
      );

  final Completer<void> accountReadStarted = Completer<void>();
  final Completer<void> accountReadFinished = Completer<void>();
  final Completer<void> _releaseAccountRead = Completer<void>();
  bool delayNextAccountRead = false;
  bool failAccountRead = false;
  String nextAccountScheduleName = 'Account schedule';
  int saveIfRevisionCalls = 0;

  @override
  String? revisionForSnapshot(Schedule schedule) => 'test-snapshot-revision';

  @override
  String? revisionForAbsentSchedule(String scheduleId) => 'test-absent-revision';

  @override
  Future<Result<Schedule>> saveIfRevision(
    Schedule schedule,
    String expectedRevision,
  ) async {
    saveIfRevisionCalls++;
    return Success(schedule);
  }

  void releaseAccountRead() {
    _releaseAccountRead.complete();
  }

  @override
  Future<Result<Schedule?>> findById(String id) async {
    if (delayNextAccountRead) {
      delayNextAccountRead = false;
      final scheduleName = nextAccountScheduleName;
      accountReadStarted.complete();
      await _releaseAccountRead.future;
      accountReadFinished.complete();
      if (failAccountRead) {
        return const PersistenceFailure<Schedule?>(
          'simulated account Schedule read failure',
        );
      }
      return Success<Schedule?>(
        Schedule(id: id, name: scheduleName),
      );
    }
    if (nextAccountScheduleName != 'Account schedule') {
      return Success<Schedule?>(
        Schedule(id: id, name: nextAccountScheduleName),
      );
    }
    return const Success<Schedule?>(null);
  }
}


class _DelayedLocalRosterSource implements LocalRosterSource {
  final Completer<void> pickStarted = Completer<void>();
  final Completer<LocalRosterDocument?> _document =
      Completer<LocalRosterDocument?>();

  void releaseWith(LocalRosterDocument document) {
    _document.complete(document);
  }

  @override
  Future<LocalRosterDocument?> pickAndRead() {
    if (!pickStarted.isCompleted) pickStarted.complete();
    return _document.future;
  }
}

class _CountingLocalRosterSource implements LocalRosterSource {
  int pickCalls = 0;

  @override
  Future<LocalRosterDocument?> pickAndRead() async {
    pickCalls++;
    return null;
  }
}
