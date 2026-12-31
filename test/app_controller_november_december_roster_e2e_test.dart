import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/controller/app_controller.dart';
import 'package:phakphum_calendar/core/di/app_dependencies.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/features/schedule/data/backend_schedule_repository.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_templates/infrastructure/shared_preferences_shift_template_repository.dart';
import 'package:phakphum_calendar/features/shift_templates/infrastructure/backend_shift_template_repository.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_command.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/calendar_sync_gateway.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_operation.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/failed_sync_repository.dart';
import 'package:phakphum_calendar/features/calendar_engine/domain/managed_calendar_event.dart';
import 'package:phakphum_calendar/features/history/infrastructure/in_memory_sync_history_repository.dart';
import 'package:phakphum_calendar/models/app_settings.dart';
import 'package:phakphum_calendar/models/roster_period.dart';
import 'package:phakphum_calendar/models/shift.dart';
import 'package:phakphum_calendar/services/local_roster_file_service.dart';
import 'package:phakphum_calendar/services/shift_parser.dart';
import 'support/in_memory_conditional_schedule_repository.dart';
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
    'AppController keeps the full import and switches November/December filters',
    () async {
      final scheduleRepository = InMemoryConditionalScheduleRepository();
      final dependencies = AppDependencies(
        syncHistoryRepository: InMemorySyncHistoryRepository(),
        failedSyncRepository: _MemoryFailedSyncRepository(),
        scheduleRepository: scheduleRepository,
      );
      final gateway = _MemoryCalendarSyncGateway();
      final controller = AppController.demo(
        auth: dependencies.googleAuthService,
        settingsService: dependencies.legacySettingsService,
        sheetsService: dependencies.legacySheetsService,
        parser: dependencies.shiftParser,
        alertService: dependencies.shiftAlertService,
        calendarService: dependencies.legacyCalendarService,
        archiveService: dependencies.driveArchiveService,
        ownershipService: dependencies.driveOwnershipService,
        localFileService: _FixtureLocalRosterSource(
          LocalRosterDocument(
            extension: 'xlsx',
            snapshots: [_novemberDecemberSnapshot()],
          ),
        ),
        scheduleRepository: dependencies.scheduleRepository,
        shiftTemplateRepository: dependencies.shiftTemplateRepository,
        legacyScheduleAdapter: dependencies.legacyScheduleAdapter,
        calendarWorkflowControllerFactory: () async =>
            dependencies.createShiftCalendarWorkflowController(gateway),
      );
      scheduleRepository.seed(controller.canonicalSchedule);
      addTearDown(controller.dispose);

      const november = RosterPeriod(year: 2026, month: 11);
      const december = RosterPeriod(year: 2026, month: 12);
      await controller.updateSettings(
        AppSettings.defaults().copyWith(
          targetName: 'นาย ทดสอบ',
          periods: const [november, december],
        ),
      );

      await controller.importLocalRosterFile();
      await controller.flushSchedulePersistence();

      expect(controller.loadedRosterShiftCount, 61);
      expect(controller.filteredRosterShiftCount, 61);
      expect(controller.monthlyRoster.assignments, hasLength(61));
      expect(controller.shifts, hasLength(61));
      expect(controller.syncRangeStart, DateTime(2026, 11, 1));
      expect(controller.syncRangeEnd, DateTime(2026, 12, 31));

      await controller.updateSettings(
        controller.settings.copyWith(periods: const [november]),
      );
      await controller.flushSchedulePersistence();

      expect(controller.loadedRosterShiftCount, 61);
      expect(controller.filteredRosterShiftCount, 30);
      expect(controller.monthlyRoster.assignments, hasLength(30));
      expect(controller.shifts, hasLength(30));
      expect(controller.shifts.first.start, DateTime(2026, 11, 1, 8));
      expect(controller.shifts.last.start, DateTime(2026, 11, 30, 8));
      expect(controller.syncRangeStart, DateTime(2026, 11, 1));
      expect(controller.syncRangeEnd, DateTime(2026, 11, 30));

      expect(controller.pendingAlertCount, 0);
      await controller.prepareCalendarSync();
      await controller.syncCalendar(userConfirmed: true);
      expect(gateway.insertAttempts, 30);
      expect(
        gateway.events.where((event) => event.start.month == 11),
        hasLength(30),
      );
      expect(
        gateway.events.where((event) => event.start.month == 12),
        isEmpty,
      );

      await controller.updateSettings(
        controller.settings.copyWith(periods: const [december]),
      );
      await controller.flushSchedulePersistence();

      expect(controller.loadedRosterShiftCount, 61);
      expect(controller.filteredRosterShiftCount, 31);
      expect(controller.monthlyRoster.assignments, hasLength(31));
      expect(controller.shifts, hasLength(31));
      expect(controller.shifts.first.start, DateTime(2026, 12, 1, 8));
      expect(controller.shifts.last.start, DateTime(2026, 12, 31, 8));
      expect(controller.syncRangeStart, DateTime(2026, 12, 1));
      expect(controller.syncRangeEnd, DateTime(2026, 12, 31));

      expect(controller.pendingAlertCount, 0);
      await controller.prepareCalendarSync();
      await controller.syncCalendar(userConfirmed: true);
      expect(gateway.insertAttempts, 61);
      expect(
        gateway.events.where((event) => event.start.month == 11),
        hasLength(30),
      );
      expect(
        gateway.events.where((event) => event.start.month == 12),
        hasLength(31),
      );
      expect(gateway.events, hasLength(61));

      await controller.updateSettings(
        controller.settings.copyWith(periods: const [november, december]),
      );
      await controller.flushSchedulePersistence();

      expect(controller.loadedRosterShiftCount, 61);
      expect(controller.filteredRosterShiftCount, 61);
      expect(controller.monthlyRoster.assignments, hasLength(61));
      expect(controller.shifts, hasLength(61));
      expect(controller.shifts.first.start, DateTime(2026, 11, 1, 8));
      expect(controller.shifts.last.start, DateTime(2026, 12, 31, 8));

      await controller.prepareCalendarSync();
      await controller.syncCalendar(userConfirmed: true);
      expect(gateway.insertAttempts, 61);
      expect(gateway.events, hasLength(61));
      expect(
        gateway.events.where((event) => event.start.month == 11),
        hasLength(30),
      );
      expect(
        gateway.events.where((event) => event.start.month == 12),
        hasLength(31),
      );
    },
  );

  test(
    'AppController imports and syncs the full 16 December–15 January period',
    () async {
      final scheduleRepository = InMemoryConditionalScheduleRepository();
      final dependencies = AppDependencies(
        syncHistoryRepository: InMemorySyncHistoryRepository(),
        failedSyncRepository: _MemoryFailedSyncRepository(),
        scheduleRepository: scheduleRepository,
      );
      final gateway = _MemoryCalendarSyncGateway();
      final controller = AppController.demo(
        auth: dependencies.googleAuthService,
        settingsService: dependencies.legacySettingsService,
        sheetsService: dependencies.legacySheetsService,
        parser: dependencies.shiftParser,
        alertService: dependencies.shiftAlertService,
        calendarService: dependencies.legacyCalendarService,
        archiveService: dependencies.driveArchiveService,
        ownershipService: dependencies.driveOwnershipService,
        localFileService: _FixtureLocalRosterSource(
          LocalRosterDocument(
            extension: 'xlsx',
            snapshots: [_decemberJanuarySnapshot()],
          ),
        ),
        scheduleRepository: dependencies.scheduleRepository,
        shiftTemplateRepository: dependencies.shiftTemplateRepository,
        legacyScheduleAdapter: dependencies.legacyScheduleAdapter,
        calendarWorkflowControllerFactory: () async =>
            dependencies.createShiftCalendarWorkflowController(gateway),
      );
      scheduleRepository.seed(controller.canonicalSchedule);
      addTearDown(controller.dispose);

      const december = RosterPeriod(year: 2026, month: 12);
      const january = RosterPeriod(year: 2027, month: 1);
      await controller.updateSettings(
        AppSettings.defaults().copyWith(
          targetName: 'นาย ทดสอบ',
          periods: const [december, january],
        ),
      );

      await controller.importLocalRosterFile();
      await controller.flushSchedulePersistence();

      expect(controller.loadedRosterShiftCount, 31);
      expect(controller.filteredRosterShiftCount, 31);
      expect(controller.monthlyRoster.assignments, hasLength(31));
      expect(controller.shifts, hasLength(31));
      expect(controller.shifts.first.start, DateTime(2026, 12, 16, 8));
      expect(controller.shifts.last.start, DateTime(2027, 1, 15, 8));
      expect(controller.syncRangeStart, DateTime(2026, 12, 1));
      expect(controller.syncRangeEnd, DateTime(2027, 1, 31));

      expect(controller.pendingAlertCount, 0);
      await controller.prepareCalendarSync();
      await controller.syncCalendar(userConfirmed: true);

      expect(gateway.insertAttempts, 31);
      expect(gateway.events, hasLength(31));
      expect(
        gateway.events.where((event) => event.start.year == 2026 &&
            event.start.month == 12),
        hasLength(16),
      );
      expect(
        gateway.events.where((event) => event.start.year == 2027 &&
            event.start.month == 1),
        hasLength(15),
      );

      await controller.updateSettings(
        controller.settings.copyWith(periods: const [december]),
      );
      await controller.flushSchedulePersistence();
      expect(controller.loadedRosterShiftCount, 31);
      expect(controller.filteredRosterShiftCount, 16);
      expect(controller.monthlyRoster.assignments, hasLength(16));
      expect(controller.shifts.first.start, DateTime(2026, 12, 16, 8));
      expect(controller.shifts.last.start, DateTime(2026, 12, 31, 8));

      await controller.updateSettings(
        controller.settings.copyWith(periods: const [january]),
      );
      await controller.flushSchedulePersistence();
      expect(controller.loadedRosterShiftCount, 31);
      expect(controller.filteredRosterShiftCount, 15);
      expect(controller.monthlyRoster.assignments, hasLength(15));
      expect(controller.shifts.first.start, DateTime(2027, 1, 1, 8));
      expect(controller.shifts.last.start, DateTime(2027, 1, 15, 8));
    },
  );

  test('signed-out production backend stores a personal import locally using guest templates', () async {
    final backend = BackendScheduleRepository(
      baseUrl: 'http://127.0.0.1',
      idTokenProvider: () async => null,
    );
    final templateApi = ConfigurationDocumentApiClient(
      baseUrl: 'http://127.0.0.1',
      idTokenProvider: () async => null,
    );
    final backendTemplateRepository = BackendShiftTemplateRepository(
      api: templateApi,
      ownerNamespaceProvider: () => null,
    );
    final dependencies = AppDependencies(
      scheduleRepository: backend,
      shiftTemplateRepository: backendTemplateRepository,
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [
            SheetSnapshot(
              title: 'ตารางส่วนตัว',
              rows: [
                ['เวรส่วนตัว ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
                ['วันที่', 1, 2, 3, 4, 5, 6, 7],
                ['GEN', '✓', null, '✓', null, null, null, null],
              ],
            ),
          ],
        ),
      ),
    );
    final guestTemplate = await dependencies.guestGridShiftTemplateRepository
        .save(
          ShiftTemplate(
            id: 'guest-personal-gen',
            code: 'UG',
            name: 'GEN',
            shortName: 'GEN',
            startTime: const Duration(hours: 7, minutes: 30),
            endTime: const Duration(hours: 12),
            workingHours: 4.5,
            color: 0xff123456,
            sortOrder: 1,
          ),
        );
    expect(guestTemplate, isA<Success<ShiftTemplate>>());
    final controller = dependencies.createAppController();
    addTearDown(() {
      controller.dispose();
      backend.close();
      templateApi.close();
    });

    await controller.initialize();
    expect(controller.auth.isSignedIn, isFalse);
    expect(controller.settings.targetName, isEmpty);
    expect(controller.error, isNull);
    await controller.importLocalRosterFile(personalRoster: true);
    await controller.flushSchedulePersistence();

    expect(controller.error, isNull);
    final stored = await SharedPreferencesScheduleRepository().findById(
      controller.canonicalSchedule.id,
    );
    expect(stored, isA<Success<Schedule?>>());
    expect((stored as Success<Schedule?>).value?.months, isNotEmpty);
    expect(
      controller.shifts.where((shift) => !shift.generated),
      hasLength(2),
    );
    expect(
      controller.shifts.map((shift) => shift.assignedName).toSet(),
      {'ส่วนตัว'},
    );
    expect(
      controller.shifts
          .where((shift) => !shift.generated)
          .map((shift) => shift.code)
          .toSet(),
      {'UG'},
    );
    expect(
      controller.shifts
          .where((shift) => !shift.generated)
          .map((shift) => shift.start),
      [
        DateTime(2026, 11, 1, 7, 30),
        DateTime(2026, 11, 3, 7, 30),
      ],
    );
  });

  test('monthly roster file review supports a personal source without Google sign-in', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [
            SheetSnapshot(
              title: 'ตารางส่วนตัว',
              rows: [
                ['เวรส่วนตัว ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
                ['วันที่', 1, 2, 3, 4, 5, 6, 7],
                ['GEN', '✓', null, '✓', null, null, null, null],
              ],
            ),
          ],
        ),
      ),
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(controller.auth.isSignedIn, isFalse);
    expect(controller.settings.targetName, isEmpty);
    await controller.updateSettings(
      controller.settings.copyWith(targetName: 'ชื่อกลุ่มเดิม'),
    );
    await controller.importLocalMonthlyRosterFile(personalRoster: true);

    expect(controller.auth.isSignedIn, isFalse);
    expect(controller.settings.targetName, 'ชื่อกลุ่มเดิม');
    expect(controller.monthlyRoster.sections, hasLength(1));
    expect(controller.monthlyRoster.assignments, hasLength(2));
    expect(controller.localSourceLabel, contains('ตารางส่วนตัว'));
    expect(controller.status, contains('ไม่ต้องลงชื่อ Google'));
  });

  test('local file import infers the only source worker without Google sign-in', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final templateRepository = await _seedShiftTemplate(
      id: 'er-day',
      code: 'ER',
      name: 'ER',
      shortName: 'ER',
      startTime: const Duration(hours: 8),
      endTime: const Duration(hours: 16),
      workingHours: 8,
    );
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
      shiftTemplateRepository: templateRepository,
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [_novemberDecemberSnapshot()],
        ),
      ),
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(controller.auth.isSignedIn, isFalse);
    expect(controller.settings.targetName, isEmpty);
    await controller.importLocalRosterFile();
    await controller.flushSchedulePersistence();

    expect(controller.auth.isSignedIn, isFalse);
    // Import retains every source month for later period selection. The
    // currently selected sync window controls the visible Schedule projection.
    expect(controller.loadedRosterShiftCount, 61);
    expect(controller.monthlyRoster.assignments, hasLength(61));
    final visible = controller.shifts.where((shift) => !shift.generated);
    expect(visible, isNotEmpty);
    expect(visible.map((shift) => shift.assignedName).toSet(), {'นาย ทดสอบ'});
  });

  test('personal import merges legacy-only tabs with a no-name monthly Grid', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final templateRepository = await _seedShiftTemplate(
      id: 'personal-gen-mixed',
      code: 'UG',
      name: 'GEN',
      shortName: 'GEN',
      startTime: const Duration(hours: 7, minutes: 30),
      endTime: const Duration(hours: 12),
      workingHours: 4.5,
    );
    final legacyShift = Shift(
      code: 'LEG',
      rowLabel: 'เวรเช้า',
      assignedName: 'นาย ก',
      start: DateTime(2026, 11, 2, 8),
      end: DateTime(2026, 11, 2, 16),
      sheetTitle: 'Legacy only',
      cell: 'B3',
      category: ShiftCategory.own,
      sourceSpreadsheetId: 'local-xlsx',
      sourceSheetId: 99,
    );
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
      shiftTemplateRepository: templateRepository,
      shiftParser: _MixedFormatRosterParser(legacyShift),
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [
            SheetSnapshot(
              title: 'ตารางส่วนตัว',
              rows: [
                ['เวรส่วนตัว ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
                ['วันที่', 1, 2, 3, 4, 5, 6, 7],
                ['GEN', '✓', null, '✓', null, null, null, null],
              ],
            ),
            SheetSnapshot(
              title: 'Legacy only',
              rows: [
                ['Legacy roster'],
                ['วันที่', 1, 2, 3, 4, 5, 6, 7],
                ['เวรเช้า', 'นาย ก', null, null, null, null, null, null],
              ],
            ),
          ],
        ),
      ),
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(controller.auth.isSignedIn, isFalse);
    await controller.importLocalRosterFile(personalRoster: true);
    await controller.flushSchedulePersistence();

    final imported = controller.shifts.where((shift) => !shift.generated);
    expect(imported, hasLength(3));
    expect(imported.map((shift) => shift.code).toSet(), {'UG', 'LEG'});
    expect(imported.map((shift) => shift.assignedName).toSet(), {'นาย ก'});
    expect(
      imported.any((shift) => _isTestAssignmentMarker(shift.assignedName)),
      isFalse,
    );
    expect(imported.any((shift) => shift.sheetTitle == 'Legacy only'), isTrue);
    expect(controller.auth.isSignedIn, isFalse);
  });

  test('personal import ignores a stale group target when the source has no employee rows', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final templateRepository = await _seedShiftTemplate(
      id: 'personal-gen',
      code: 'UG',
      name: 'GEN',
      shortName: 'GEN',
      startTime: const Duration(hours: 7, minutes: 30),
      endTime: const Duration(hours: 12),
      workingHours: 4.5,
    );
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
      shiftTemplateRepository: templateRepository,
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [
            SheetSnapshot(
              title: 'ตารางส่วนตัว',
              rows: [
                ['เวรส่วนตัว ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
                ['วันที่', 1, 2, 3, 4, 5, 6, 7],
                ['GEN', '✓', null, '✓', null, null, null, null],
              ],
            ),
          ],
        ),
      ),
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(controller.auth.isSignedIn, isFalse);
    expect(controller.settings.targetName, isEmpty);
    // A remembered group-search name must not be mistaken for a worker
    // identity requirement in an explicitly selected personal Grid import.
    await controller.updateSettings(
      controller.settings.copyWith(targetName: 'ชื่อกลุ่มเดิม'),
    );
    await controller.importLocalRosterFile(personalRoster: true);
    await controller.flushSchedulePersistence();

    expect(controller.settings.targetName, 'ชื่อกลุ่มเดิม');
    final imported = controller.shifts.where((shift) => !shift.generated);
    expect(imported, hasLength(2));
    expect(imported.map((shift) => shift.assignedName).toSet(), {'ส่วนตัว'});
    expect(imported.map((shift) => shift.code).toSet(), {'UG'});
    expect(imported.map((shift) => shift.start), [
      DateTime(2026, 11, 1, 7, 30),
      DateTime(2026, 11, 3, 7, 30),
    ]);
    expect(controller.auth.isSignedIn, isFalse);
  });


  test('personal import does not clear an existing Schedule when a monthly section has no mapped shifts', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [
            SheetSnapshot(
              title: 'ตารางส่วนตัว',
              rows: [
                ['เวรส่วนตัว ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
                ['วันที่', 1, 2, 3, 4, 5, 6, 7],
                ['GEN', '✓', null, null, null, null, null, null],
              ],
            ),
          ],
        ),
      ),
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);
    await controller.initialize();

    final existing = controller.canonicalSchedule.copyWith(
      months: [ScheduleMonth.empty(DateTime(2026, 11))],
    );
    await controller.adoptCanonicalSchedule(existing, persist: false);
    scheduleRepository.seed(existing);

    await controller.importLocalRosterFile(personalRoster: true);
    await controller.flushSchedulePersistence();

    expect(controller.monthlyRoster.sections, isNotEmpty);
    expect(controller.monthlyRosterConversion.unconvertedAssignments, isNotEmpty);
    expect(controller.monthlyRosterConversion.shifts, isEmpty);
    expect(controller.shifts.where((shift) => !shift.generated), isEmpty);
    expect(controller.status, contains('ตารางเดิมยังคงอยู่'));
    expect(scheduleRepository.saved, isEmpty);
    final stored = await scheduleRepository.findById(existing.id);
    expect(stored, isA<Success<Schedule?>>());
    expect((stored as Success<Schedule?>).value?.months, hasLength(1));
  });

  test('personal import normalizes emoji-style assignment marker variants', () async {
    for (final marker in ['✔️', '☑️']) {
      final scheduleRepository = InMemoryConditionalScheduleRepository();
      final dependencies = AppDependencies(
        syncHistoryRepository: InMemorySyncHistoryRepository(),
        failedSyncRepository: _MemoryFailedSyncRepository(),
        scheduleRepository: scheduleRepository,
        shiftParser: _MarkerRosterParser(marker),
        localRosterFileService: _FixtureLocalRosterSource(
          LocalRosterDocument(
            extension: 'xlsx',
            snapshots: [
              SheetSnapshot(title: 'Legacy only', rows: [['Legacy roster']]),
            ],
          ),
        ),
      );
      final controller = dependencies.createAppController();
      await controller.initialize();
      await controller.updateSettings(
        controller.settings.copyWith(targetName: marker),
      );

      await controller.importLocalRosterFile(personalRoster: true);
      await controller.flushSchedulePersistence();

      expect(
        controller.shifts.where((shift) => !shift.generated),
        isEmpty,
        reason: '$marker must not be treated as a worker identity, including when configured as the target',
      );
      expect(controller.status, contains('ตารางเดิมยังคงอยู่'));
      expect(scheduleRepository.saved, isEmpty);
      controller.dispose();
    }
  });

  test('personal import filters overlapping legacy worker names exactly', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final ann = Shift(
      code: 'ANN',
      rowLabel: 'เวรเช้า',
      assignedName: 'Ann',
      start: DateTime(2026, 11, 1, 8),
      end: DateTime(2026, 11, 1, 16),
      sheetTitle: 'Legacy only',
      cell: 'B2',
      category: ShiftCategory.own,
    );
    final annette = Shift(
      code: 'ANNETTE',
      rowLabel: 'เวรบ่าย',
      assignedName: 'Annette',
      start: DateTime(2026, 11, 2, 8),
      end: DateTime(2026, 11, 2, 16),
      sheetTitle: 'Legacy only',
      cell: 'B3',
      category: ShiftCategory.own,
    );
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
      shiftParser: _OverlappingNameRosterParser([ann, annette]),
      localRosterFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [
            SheetSnapshot(title: 'Legacy only', rows: [['Legacy roster']]),
          ],
        ),
      ),
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.updateSettings(
      controller.settings.copyWith(targetName: 'Ann'),
    );

    await controller.importLocalRosterFile(personalRoster: true);
    await controller.flushSchedulePersistence();

    final imported = controller.shifts.where((shift) => !shift.generated);
    expect(imported, hasLength(1));
    expect(imported.single.code, 'ANN');
    expect(imported.single.assignedName, 'Ann');
    expect(imported.single.cell, 'B2');
  });

  test('rejects Calendar sync when the Schedule changes after preview', () async {
    final scheduleRepository = InMemoryConditionalScheduleRepository();
    final dependencies = AppDependencies(
      syncHistoryRepository: InMemorySyncHistoryRepository(),
      failedSyncRepository: _MemoryFailedSyncRepository(),
      scheduleRepository: scheduleRepository,
    );
    final gateway = _MemoryCalendarSyncGateway();
    final controller = AppController.demo(
      auth: dependencies.googleAuthService,
      settingsService: dependencies.legacySettingsService,
      sheetsService: dependencies.legacySheetsService,
      parser: dependencies.shiftParser,
      alertService: dependencies.shiftAlertService,
      calendarService: dependencies.legacyCalendarService,
      archiveService: dependencies.driveArchiveService,
      ownershipService: dependencies.driveOwnershipService,
      localFileService: _FixtureLocalRosterSource(
        LocalRosterDocument(
          extension: 'xlsx',
          snapshots: [_novemberDecemberSnapshot()],
        ),
      ),
      scheduleRepository: dependencies.scheduleRepository,
      shiftTemplateRepository: dependencies.shiftTemplateRepository,
      legacyScheduleAdapter: dependencies.legacyScheduleAdapter,
      calendarWorkflowControllerFactory: () async =>
          dependencies.createShiftCalendarWorkflowController(gateway),
    );
    scheduleRepository.seed(controller.canonicalSchedule);
    addTearDown(controller.dispose);

    await controller.updateSettings(
      AppSettings.defaults().copyWith(
        targetName: 'นาย ทดสอบ',
        periods: const [
          RosterPeriod(year: 2026, month: 11),
          RosterPeriod(year: 2026, month: 12),
        ],
      ),
    );
    await controller.importLocalRosterFile();
    await controller.flushSchedulePersistence();

    expect(controller.pendingAlertCount, 0);
    await controller.prepareCalendarSync();
    await controller.adoptCanonicalSchedule(
      controller.canonicalSchedule.copyWith(name: 'Changed after preview'),
      persist: false,
    );

    await expectLater(
      controller.syncCalendar(userConfirmed: true),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('ตารางเวรเปลี่ยนหลัง Preview'),
        ),
      ),
    );
    expect(gateway.insertAttempts, 0);
    expect(gateway.events, isEmpty);
  });
}

class _MemoryFailedSyncRepository implements FailedSyncRepository {
  final Map<String, List<FailedSyncOperation>> records = {};

  @override
  Future<void> clearHistory(String historyId) async {
    records.remove(historyId);
  }

  @override
  Future<List<FailedSyncOperation>> listForHistory(String historyId) async {
    return List.unmodifiable(records[historyId] ?? const []);
  }

  @override
  Future<void> replaceForHistory(
    String historyId,
    List<FailedSyncOperation> operations,
  ) async {
    if (operations.isEmpty) {
      records.remove(historyId);
    } else {
      records[historyId] = List.unmodifiable(operations);
    }
  }
}

class _MemoryCalendarSyncGateway implements CalendarSyncGateway {
  final events = <ManagedCalendarEvent>[];
  int insertAttempts = 0;

  @override
  Future<void> delete({
    required String eventId,
    String calendarId = 'primary',
  }) async {
    events.removeWhere((event) => event.eventId == eventId);
  }

  @override
  Future<ManagedCalendarEvent> insert(CalendarSyncCommand command) async {
    insertAttempts++;
    final event = ManagedCalendarEvent(
      eventId: 'event-$insertAttempts',
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
    );
    events.add(event);
    return event;
  }

  @override
  Future<List<ManagedCalendarEvent>> listManagedEvents({
    required DateTime timeMin,
    required DateTime timeMax,
    String calendarId = 'primary',
  }) async {
    return events
        .where(
          (event) =>
              event.start.isBefore(timeMax) && event.end.isAfter(timeMin),
        )
        .toList(growable: false);
  }

  @override
  Future<ManagedCalendarEvent> update({
    required String eventId,
    required CalendarSyncCommand command,
  }) async {
    final event = ManagedCalendarEvent(
      eventId: eventId,
      syncId: command.syncId,
      title: command.title,
      start: command.start,
      end: command.end,
      description: command.description,
      colorId: command.colorId,
    );
    final index = events.indexWhere((item) => item.eventId == eventId);
    if (index >= 0) events[index] = event;
    return event;
  }
}

class _MarkerRosterParser
    implements RosterShiftParser, AllPeriodRosterShiftParser, FullRosterShiftParser {
  _MarkerRosterParser(String marker)
    : shift = Shift(
        code: 'MARKER',
        rowLabel: 'เวรเช้า',
        assignedName: marker,
        start: DateTime(2026, 11, 1, 8),
        end: DateTime(2026, 11, 1, 16),
        sheetTitle: 'Legacy only',
        cell: 'B2',
        category: ShiftCategory.own,
      );

  final Shift shift;

  @override
  List<Shift> parse({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
    required int year,
    required int month,
  }) => shift.assignedName.contains(targetName) ? [shift] : const [];

  @override
  List<Shift> parseAllPeriods({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
  }) => shift.assignedName.contains(targetName) ? [shift] : const [];

  @override
  List<Shift> parseAllWorkersAllPeriods({
    required List<SheetSnapshot> snapshots,
  }) => [shift];
}

class _OverlappingNameRosterParser
    implements RosterShiftParser, AllPeriodRosterShiftParser, FullRosterShiftParser {
  const _OverlappingNameRosterParser(this.shifts);

  final List<Shift> shifts;

  List<Shift> _matching(String targetName) => shifts
      .where(
        (shift) => shift.assignedName.toLowerCase().contains(
          targetName.toLowerCase(),
        ),
      )
      .toList(growable: false);

  @override
  List<Shift> parse({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
    required int year,
    required int month,
  }) => _matching(targetName);

  @override
  List<Shift> parseAllPeriods({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
  }) => _matching(targetName);

  @override
  List<Shift> parseAllWorkersAllPeriods({
    required List<SheetSnapshot> snapshots,
  }) => List.unmodifiable(shifts);
}

class _MixedFormatRosterParser
    implements RosterShiftParser, AllPeriodRosterShiftParser, FullRosterShiftParser {
  const _MixedFormatRosterParser(this.legacyShift);

  final Shift legacyShift;

  bool _hasLegacySheet(List<SheetSnapshot> snapshots) =>
      snapshots.any((snapshot) => snapshot.title == 'Legacy only');

  @override
  List<Shift> parse({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
    required int year,
    required int month,
  }) =>
      _hasLegacySheet(snapshots) &&
          legacyShift.assignedName.toLowerCase().contains(targetName.toLowerCase())
      ? [legacyShift]
      : const [];

  @override
  List<Shift> parseAllPeriods({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
  }) =>
      _hasLegacySheet(snapshots) &&
          legacyShift.assignedName.toLowerCase().contains(targetName.toLowerCase())
      ? [legacyShift]
      : const [];

  @override
  List<Shift> parseAllWorkersAllPeriods({
    required List<SheetSnapshot> snapshots,
  }) =>
      _hasLegacySheet(snapshots) ? [legacyShift] : const [];
}

bool _isTestAssignmentMarker(String value) =>
    const {'✓', '✔', '☑', '☒', '✅', '✕', '✖', '×', 'x', 'X'}
        .contains(value.trim().replaceAll(RegExp(r'[\uFE0E\uFE0F]'), ''));

class _FixtureLocalRosterSource implements LocalRosterSource {
  const _FixtureLocalRosterSource(this.document);

  final LocalRosterDocument document;

  @override
  Future<LocalRosterDocument?> pickAndRead() async => document;
}

Future<SharedPreferencesShiftTemplateRepository> _seedShiftTemplate({
  required String id,
  required String code,
  required String name,
  required String shortName,
  required Duration startTime,
  required Duration endTime,
  required double workingHours,
}) async {
  final repository = SharedPreferencesShiftTemplateRepository();
  final result = await repository.save(
    ShiftTemplate(
      id: id,
      code: code,
      name: name,
      shortName: shortName,
      startTime: startTime,
      endTime: endTime,
      color: 0xFF4527A0,
      workingHours: workingHours,
    ),
  );
  expect(result, isA<Success<ShiftTemplate>>());
  return repository;
}

SheetSnapshot _decemberJanuarySnapshot() {
  return SheetSnapshot(
    title: 'ตารางเวร ธันวาคม 2569 - มกราคม 2570',
    rows: [
      ['เวรหลัก 16 ธันวาคม 2569 - 31 ธันวาคม 2569'],
      ['วันที่', ...List<int>.generate(16, (index) => index + 16)],
      ['ER', ...List<String>.filled(16, 'นาย ทดสอบ')],
      [],
      ['เวรหลัก 1 มกราคม 2570 - 15 มกราคม 2570'],
      ['วันที่', ...List<int>.generate(15, (index) => index + 1)],
      ['ER', ...List<String>.filled(15, 'นาย ทดสอบ')],
    ],
  );
}

SheetSnapshot _novemberDecemberSnapshot() {
  const title = 'ตารางเวร พฤศจิกายน-ธันวาคม 2569';
  return SheetSnapshot(
    title: title,
    rows: [
      [
        'เวรหลัก 1 พฤศจิกายน 2569 - 15 พฤศจิกายน 2569',
      ],
      ['วันที่', ...List<int>.generate(15, (index) => index + 1)],
      ['ER', ...List<String>.filled(15, 'นาย ทดสอบ')],
      [],
      [
        'เวรเสริม 16 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569',
      ],
      ['วันที่', ...List<int>.generate(15, (index) => index + 16)],
      ['ER', ...List<String>.filled(15, 'นาย ทดสอบ')],
      [],
      [
        'เวรหลัก 1 ธันวาคม 2569 - 15 ธันวาคม 2569',
      ],
      ['วันที่', ...List<int>.generate(15, (index) => index + 1)],
      ['ER', ...List<String>.filled(15, 'นาย ทดสอบ')],
      [],
      [
        'เวรเสริม 16 ธันวาคม 2569 - 31 ธันวาคม 2569',
      ],
      ['วันที่', ...List<int>.generate(16, (index) => index + 16)],
      ['ER', ...List<String>.filled(16, 'นาย ทดสอบ')],
    ],
  );
}
