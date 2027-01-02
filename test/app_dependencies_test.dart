import 'dart:async';
import 'dart:typed_data';

import 'package:excel_ce/excel_ce.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/app.dart';
import 'package:phakphum_calendar/core/di/app_dependencies.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/excel_import/application/import_engine.dart';
import 'support/in_memory_conditional_schedule_repository.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/pages/import_excel_page.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/widgets/excel_preview_table.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/widgets/worksheet_list.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/presentation/pages/grid_roster_review_page.dart';
import 'package:phakphum_calendar/features/rule_engine/domain/default_schedule_rules.dart'
    as legacy;
import 'package:phakphum_calendar/features/rule_engine/domain/schedule_rule.dart'
    as legacy;
import 'package:phakphum_calendar/features/rules/application/schedule_validation_service.dart';
import 'package:phakphum_calendar/features/rules/domain/schedule_rules.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_templates/infrastructure/shared_preferences_shift_template_repository.dart';
import 'package:phakphum_calendar/models/app_settings.dart';
import 'package:phakphum_calendar/models/shift.dart';
import 'package:phakphum_calendar/services/google_auth_service.dart';
import 'package:phakphum_calendar/services/settings_service.dart';
import 'package:phakphum_calendar/services/shift_parser.dart';
import 'package:phakphum_calendar/ui/app_shell.dart';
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
    'Google integration gateways require the active Google account',
    () async {
      final dependencies = AppDependencies.production();

      await expectLater(
        dependencies.createGoogleCalendarGateway(),
        throwsStateError,
      );
      await expectLater(
        dependencies.createGoogleDriveGateway(),
        throwsStateError,
      );
      await expectLater(
        dependencies.createGoogleSheetsGateway(),
        throwsStateError,
      );
      await expectLater(
        dependencies.createGoogleEmployeeSyncService(),
        throwsStateError,
      );
      await expectLater(
        dependencies.createGoogleContactsService(),
        throwsStateError,
      );
    },
  );

  test('composition root injects services into AppController', () async {
    final auth = _FakeGoogleAuthService();
    final settings = _FakeSettingsService();
    final dependencies = AppDependencies(
      googleAuthService: auth,
      legacySettingsService: settings,
    );
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);

    expect(controller.auth, same(auth));

    await controller.initialize();

    expect(settings.loadCalls, 1);
    expect(auth.initializeCalls, 1);
    expect(controller.settings.refreshSeconds, 17);
  });

  testWidgets('app startup resolves through AppDependencies', (tester) async {
    final auth = _FakeGoogleAuthService();
    final settings = _FakeSettingsService();
    final dependencies = AppDependencies(
      googleAuthService: auth,
      legacySettingsService: settings,
    );

    await tester.pumpWidget(ShiftToolsApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
    expect(settings.loadCalls, 1);
    expect(auth.initializeCalls, 1);
  });

  testWidgets(
    'signed-out file import opens guest-local Grid intake without Google sign-in',
    (tester) async {
      expect(
        SharedPreferencesAsyncPlatform.instance,
        isA<InMemorySharedPreferencesAsync>(),
        reason: 'Guest import must use isolated async preferences in the test harness.',
      );
      final auth = _FakeGoogleAuthService();
      final guestStorage = _MemoryScheduleKeyValueStore();
      final dependencies = AppDependencies(
        googleAuthService: auth,
        legacySettingsService: _FakeSettingsService(),
        excelReaderService: ExcelReaderService(
          filePicker: () async => _guestWorkbookFile(),
        ),
        guestGridScheduleStore: guestStorage,
      );

      await tester.pumpWidget(ShiftToolsApp(dependencies: dependencies));
      await tester.pumpAndSettle();

      expect(auth.isSignedIn, isFalse);
      final appContext = tester.element(find.byType(AppShell));
      unawaited(
        Navigator.of(appContext).pushNamed(ImportExcelPage.routeName),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ImportExcelPage), findsOneWidget);
      final chooseExcelButton = find.text('เลือกไฟล์ Excel');
      expect(chooseExcelButton, findsOneWidget);
      await tester.scrollUntilVisible(
        chooseExcelButton,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(chooseExcelButton);
      await tester.pumpAndSettle();

      expect(find.text('roster.xlsx'), findsOneWidget);
      // Grid analysis is available only after a worksheet is selected.
      final rosterWorksheet = find.text('Roster');
      expect(rosterWorksheet, findsOneWidget);
      final rosterWorksheetTile = find.ancestor(
        of: rosterWorksheet,
        matching: find.byType(ListTile),
      );
      expect(rosterWorksheetTile, findsOneWidget);
      final availableWorksheets = tester.widget<WorksheetList>(
        find.byType(WorksheetList),
      );
      expect(
        availableWorksheets.enabled,
        isTrue,
        reason: 'Worksheet selection must be enabled after the workbook loads.',
      );
      await tester.ensureVisible(rosterWorksheetTile);
      await tester.pumpAndSettle();
      await tester.tap(rosterWorksheetTile);
      await tester.pumpAndSettle();

      final selectedWorksheets = tester.widget<WorksheetList>(
        find.byType(WorksheetList),
      );
      expect(
        selectedWorksheets.selectedWorksheet?.name,
        'Roster',
        reason: 'Tapping the worksheet must complete selection before Grid analysis.',
      );
      expect(find.byType(ExcelPreviewTable), findsOneWidget);
      final activeImportRoute = tester.widget<ImportExcelPage>(
        find.byType(ImportExcelPage),
      );
      expect(activeImportRoute.gridRosterWorkflow, isNotNull);
      expect(activeImportRoute.employeeRepository, isNotNull);
      expect(activeImportRoute.shiftTemplateControllerFactory, isNotNull);

      final gridAnalysisButton =
          find.text('วิเคราะห์ตารางแบบ Grid ทุก Worksheet');
      expect(gridAnalysisButton, findsOneWidget);
      await tester.scrollUntilVisible(
        gridAnalysisButton,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(gridAnalysisButton);
      Future<void> pumpUntilVisible(Finder target) async {
        for (var attempt = 0;
            attempt < 240 && target.evaluate().isEmpty;
            attempt++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(
          target,
          findsAtLeastNWidgets(1),
          reason: 'Expected the asynchronous Grid import flow to reach $target. '
            'SnackBars=${tester.widgetList<SnackBar>(find.byType(SnackBar)).map((snackBar) => (snackBar.content as Text).data).join(' | ')}',
        );
      }

      await pumpUntilVisible(
        find.text('ประเภทตารางจากไฟล์ในอุปกรณ์'),
      );

      final activeImportPage =
          tester.widget<ImportExcelPage>(find.byType(ImportExcelPage));
      final activeGuestWorkflow = activeImportPage.gridRosterWorkflow!;
      expect(activeGuestWorkflow.localOnly, isTrue);
      final snackBarMessages = tester
          .widgetList<SnackBar>(find.byType(SnackBar))
          .map((snackBar) => (snackBar.content as Text).data)
          .whereType<String>()
          .join(' | ');
      expect(
        find.text('ประเภทตารางจากไฟล์ในอุปกรณ์'),
        findsOneWidget,
        reason: 'Guest Grid action did not reach the guest-mode chooser. '
            'localOnly=${activeGuestWorkflow.localOnly}; '
            'snackBars=$snackBarMessages',
      );
      expect(find.text('ตารางส่วนตัว'), findsOneWidget);
      expect(find.text('ตารางกลุ่ม'), findsOneWidget);
      expect(auth.isSignedIn, isFalse);
      expect(auth.initializeCalls, 1);

      await tester.tap(find.text('ตารางส่วนตัว'));
      await pumpUntilVisible(find.text('ตรวจสอบตารางเวรแบบ Grid'));

      expect(find.text('ตรวจสอบตารางเวรแบบ Grid'), findsOneWidget);
      final guestEmployees = await dependencies.gridEmployeeRepository.findAll(
        activeOnly: false,
      );
      expect(
        guestEmployees.fold(
          onSuccess: (employees) =>
              employees.any((employee) => employee.firstName == 'Anan'),
          onFailure: (_) => false,
        ),
        isTrue,
        reason: 'A signed-out import must persist source identity locally.',
      );
      expect(auth.isSignedIn, isFalse);

      // Confirm a real reviewer decision and commit the canonical Schedule.
      final reviewPage = tester.widget<GridRosterReviewPage>(
        find.byType(GridRosterReviewPage),
      );
      expect(reviewPage.contextSnapshot.session.assignments, hasLength(1));
      final sourceAssignment =
          reviewPage.contextSnapshot.session.assignments.single.source;
      final sourceAssignmentId = GridRosterCanonicalConverter.assignmentId(
        reviewPage.contextSnapshot.session.sourceFingerprint,
        sourceAssignment,
      );
      expect(reviewPage.defaultEmployeeId, isNotNull);

      final reviewerField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'รหัสหรือชื่อผู้ตรวจสอบ',
      );
      expect(reviewerField, findsOneWidget);
      await tester.enterText(reviewerField, 'guest-import-e2e');

      final includeAssignment = find.ancestor(
        of: find.text('นำรายการนี้เข้า Schedule'),
        matching: find.byType(CheckboxListTile),
      );
      expect(includeAssignment, findsOneWidget);
      final reviewList = find.byKey(
        const ValueKey('grid-roster-review-list'),
      );
      expect(reviewList, findsOneWidget);
      final reviewScrollable = find.descendant(
        of: reviewList,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      expect(reviewScrollable, findsOneWidget);
      await tester.scrollUntilVisible(
        includeAssignment,
        160,
        scrollable: reviewScrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(includeAssignment);
      await tester.pumpAndSettle();
      expect(
        includeAssignment.hitTestable(),
        findsOneWidget,
        reason: 'The Schedule inclusion checkbox must be inside the visible review list before tapping.',
      );
      await tester.tap(includeAssignment);
      await tester.pumpAndSettle();

      final startTimeField = find.byKey(
        ValueKey('shift-start-$sourceAssignmentId'),
      );
      final endTimeField = find.byKey(
        ValueKey('shift-end-$sourceAssignmentId'),
      );
      expect(startTimeField, findsOneWidget);
      expect(endTimeField, findsOneWidget);
      await tester.ensureVisible(startTimeField);
      await tester.enterText(startTimeField, '08:00');
      await tester.ensureVisible(endTimeField);
      await tester.enterText(endTimeField, '16:00');

      final commitButton = find.text('ยืนยันรายการที่เลือกและบันทึก');
      expect(commitButton, findsOneWidget);
      await tester.ensureVisible(commitButton);
      await tester.tap(commitButton);
      await pumpUntilVisible(find.text('บันทึกตารางเวรจาก Grid แล้ว'));
      // The parent route shows the success status as the review route's
      // reverse transition completes.
      await tester.pumpAndSettle();

      expect(find.byType(GridRosterReviewPage).hitTestable(), findsNothing);
      expect(
        find.text('บันทึกตารางเวรจาก Grid แล้ว'),
        findsAtLeastNWidgets(1),
      );

      final guestWorkflow = dependencies.createGridRosterImportWorkflow();
      final savedScheduleResult = await dependencies.guestGridScheduleRepository
          .findById('imported');
      final savedSchedule = savedScheduleResult.fold(
        onSuccess: (schedule) => schedule,
        onFailure: (_) => null,
      );
      expect(savedSchedule, isNotNull);
      final committedAssignments = savedSchedule!.months
          .expand((month) => month.days)
          .expand((day) => day.assignments)
          .toList(growable: false);
      expect(committedAssignments, hasLength(1));
      expect(
        committedAssignments.single.employee.id,
        reviewPage.defaultEmployeeId,
      );
      expect(
        committedAssignments.single.shift.startTime,
        const Duration(hours: 8),
      );
      expect(
        committedAssignments.single.shift.endTime,
        const Duration(hours: 16),
      );

      final committedBundle = await guestWorkflow.journal.recover('imported');
      expect(committedBundle, isNotNull);
      expect(committedBundle!.provenance.lifecycle.name, 'committed');
      expect(committedBundle.provenance.assignments, hasLength(1));
      expect(
        committedBundle.provenance.assignments.single.reviewDecision.name,
        'include',
      );
      expect(
        committedBundle.provenance.assignments.single.reviewerId,
        'guest-import-e2e',
      );
      expect(
        committedBundle.provenance.assignments.single.canonicalEmployeeId,
        reviewPage.defaultEmployeeId,
      );
      final acceptedFingerprint =
          guestWorkflow.scheduleFingerprint(savedSchedule);
      expect(
        committedBundle.provenance.acceptedScheduleFingerprint,
        acceptedFingerprint,
      );
      expect(
        guestWorkflow.scheduleFingerprint(committedBundle.schedule),
        acceptedFingerprint,
      );

      // A fresh dependency graph backed by the same device-local store must
      // read back both the canonical Schedule and committed journal. The
      // account-owned employee directory remains isolated.
      final restartedDependencies = AppDependencies(
        googleAuthService: auth,
        legacySettingsService: _FakeSettingsService(),
        guestGridScheduleStore: guestStorage,
      );
      expect(
        restartedDependencies.gridEmployeeRepository,
        isNot(same(dependencies.gridEmployeeRepository)),
      );
      final reloadedGuestEmployees = await restartedDependencies
          .gridEmployeeRepository
          .findAll(activeOnly: false);
      expect(
        reloadedGuestEmployees.fold(
          onSuccess: (employees) =>
              employees.any((employee) => employee.firstName == 'Anan'),
          onFailure: (_) => false,
        ),
        isTrue,
        reason: 'Guest identity must survive dependency graph recreation.',
      );
      final accountEmployees = await restartedDependencies.employeeRepository
          .findAll(activeOnly: false);
      expect(
        accountEmployees.fold(
          onSuccess: (employees) =>
              employees.any((employee) => employee.firstName == 'Anan'),
          onFailure: (_) => false,
        ),
        isFalse,
        reason: 'Guest-local identities must not leak into account directory.',
      );
      final reloadedScheduleResult = await restartedDependencies
          .guestGridScheduleRepository
          .findById('imported');
      final reloadedSchedule = reloadedScheduleResult.fold(
        onSuccess: (schedule) => schedule,
        onFailure: (_) => null,
      );
      expect(reloadedSchedule, isNotNull);
      final restartedWorkflow =
          restartedDependencies.createGridRosterImportWorkflow();
      final reloadedBundle = await restartedWorkflow.journal.recover('imported');
      expect(reloadedBundle, isNotNull);
      expect(
        restartedWorkflow.scheduleFingerprint(reloadedSchedule!),
        reloadedBundle!.provenance.acceptedScheduleFingerprint,
      );
      expect(
        reloadedBundle.provenance.lifecycle.name,
        'committed',
      );
      expect(auth.isSignedIn, isFalse);

      // Pop the route through the Navigator that owns the import page.
      // Platform pop dispatch can require a back affordance that this Material
      // route does not expose in the test environment.
      final importRouteContext = tester.element(find.byType(ImportExcelPage));
      Navigator.of(importRouteContext).pop();
      await tester.pumpAndSettle();

      expect(find.byType(ImportExcelPage), findsNothing);
      expect(auth.isSignedIn, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'guest repeat import rejects unchanged duplicates and re-reviews changed source revisions',
    (tester) async {
      expect(
        SharedPreferencesAsyncPlatform.instance,
        isA<InMemorySharedPreferencesAsync>(),
      );
      final auth = _FakeGoogleAuthService();
      final guestStorage = _MemoryScheduleKeyValueStore();
      final unchangedSource = _guestWorkbookFile();
      final changedSource = _guestWorkbookFile(assignedDay: 25);
      final pickedFiles = <ImportFile>[
        unchangedSource,
        unchangedSource,
        changedSource,
      ];
      final dependencies = AppDependencies(
        googleAuthService: auth,
        legacySettingsService: _FakeSettingsService(),
        excelReaderService: ExcelReaderService(
          filePicker: () async => pickedFiles.removeAt(0),
        ),
        guestGridScheduleStore: guestStorage,
      );

      await tester.pumpWidget(ShiftToolsApp(dependencies: dependencies));
      await tester.pumpAndSettle();

      Future<void> pumpUntilVisible(Finder target) async {
        for (var attempt = 0;
            attempt < 240 && target.evaluate().isEmpty;
            attempt++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final snackBars = tester
            .widgetList<SnackBar>(find.byType(SnackBar))
            .map((item) => (item.content as Text).data)
            .join(' | ');
        expect(
          target,
          findsAtLeastNWidgets(1),
          reason: 'Expected guest import flow to reach $target. SnackBars=$snackBars',
        );
      }

      Future<GridRosterReviewPage> openGuestReview() async {
        final appContext = tester.element(find.byType(AppShell));
        unawaited(
          Navigator.of(appContext).pushNamed(ImportExcelPage.routeName),
        );
        await tester.pumpAndSettle();

        final chooseExcelButton = find.text('เลือกไฟล์ Excel');
        await tester.scrollUntilVisible(
          chooseExcelButton,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(chooseExcelButton);
        await tester.pumpAndSettle();
        await pumpUntilVisible(find.text('roster.xlsx'));

        final rosterWorksheet = find.text('Roster');
        final rosterWorksheetTile = find.ancestor(
          of: rosterWorksheet,
          matching: find.byType(ListTile),
        );
        await tester.ensureVisible(rosterWorksheetTile);
        await tester.tap(rosterWorksheetTile);
        await tester.pumpAndSettle();

        final gridAnalysisButton =
            find.text('วิเคราะห์ตารางแบบ Grid ทุก Worksheet');
        await tester.scrollUntilVisible(
          gridAnalysisButton,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(gridAnalysisButton);
        // Grid analysis keeps an indeterminate progress animation active while
        // the workbook is scanned; poll for the next state instead of waiting
        // for every frame to settle.
        await tester.pump();
        await pumpUntilVisible(find.text('ประเภทตารางจากไฟล์ในอุปกรณ์'));
        expect(auth.isSignedIn, isFalse);
        await tester.tap(find.text('ตารางส่วนตัว'));
        await pumpUntilVisible(find.byType(GridRosterReviewPage));
        return tester.widget<GridRosterReviewPage>(
          find.byType(GridRosterReviewPage),
        );
      }

      Future<String> confirmOneAssignment(
        GridRosterReviewPage reviewPage,
      ) async {
        expect(reviewPage.contextSnapshot.session.assignments, hasLength(1));
        expect(reviewPage.defaultEmployeeId, isNotNull);
        final source =
            reviewPage.contextSnapshot.session.assignments.single.source;
        final sourceAssignmentId = GridRosterCanonicalConverter.assignmentId(
          reviewPage.contextSnapshot.session.sourceFingerprint,
          source,
        );

        final reviewerField = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == 'รหัสหรือชื่อผู้ตรวจสอบ',
        );
        await tester.ensureVisible(reviewerField);
        await tester.enterText(reviewerField, 'guest-repeat-e2e');
        final includeAssignment = find.ancestor(
          of: find.text('นำรายการนี้เข้า Schedule'),
          matching: find.byType(CheckboxListTile),
        );
        final reviewList = find.byKey(
          const ValueKey('grid-roster-review-list'),
        );
        final reviewScrollable = find.descendant(
          of: reviewList,
          matching: find.byType(Scrollable),
        );
        // Scroll the owning review ListView, not an ancestor route scrollable.
        // ensureVisible alone can leave a lazily laid-out child outside the
        // 600 px test viewport on Windows.
        await tester.scrollUntilVisible(
          includeAssignment,
          240,
          scrollable: reviewScrollable.first,
        );
        await tester.ensureVisible(includeAssignment);
        await tester.pumpAndSettle();
        // Keep scrolling the owning list until the entire tile is inside the
        // test viewport. ensureVisible can leave a tall row below the viewport
        // after the reviewer field has changed focus on smaller test surfaces.
        for (var attempt = 0;
            attempt < 8 && includeAssignment.hitTestable().evaluate().isEmpty;
            attempt++) {
          final position = tester
              .state<ScrollableState>(reviewScrollable.first)
              .position;
          final nextOffset = (position.pixels + 160).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          );
          if (nextOffset == position.pixels) {
            break;
          }
          position.jumpTo(nextOffset);
          await tester.pumpAndSettle();
        }
        expect(
          includeAssignment.hitTestable(),
          findsOneWidget,
          reason: 'The changed-revision approval checkbox must be visible before tapping.',
        );
        expect(
          tester.widget<CheckboxListTile>(includeAssignment).value,
          isFalse,
          reason: 'A new source revision must not inherit the prior approval.',
        );
        await tester.tap(includeAssignment);
        await tester.pumpAndSettle();

        final startTimeField = find.byKey(
          ValueKey('shift-start-$sourceAssignmentId'),
        );
        final endTimeField = find.byKey(
          ValueKey('shift-end-$sourceAssignmentId'),
        );
        await tester.ensureVisible(startTimeField);
        await tester.enterText(startTimeField, '08:00');
        await tester.ensureVisible(endTimeField);
        await tester.enterText(endTimeField, '16:00');
        return sourceAssignmentId;
      }

      Future<void> closeImportRoute() async {
        final routeContext = tester.element(find.byType(ImportExcelPage));
        Navigator.of(routeContext).pop();
        await tester.pumpAndSettle();
      }

      final firstReview = await openGuestReview();
      final firstFingerprint =
          firstReview.contextSnapshot.session.sourceFingerprint;
      await confirmOneAssignment(firstReview);
      await tester.ensureVisible(find.text('ยืนยันรายการที่เลือกและบันทึก'));
      await tester.tap(find.text('ยืนยันรายการที่เลือกและบันทึก'));
      await pumpUntilVisible(find.text('บันทึกตารางเวรจาก Grid แล้ว'));
      await tester.pumpAndSettle();

      final firstWorkflow = dependencies.createGridRosterImportWorkflow();
      final firstBundle = await firstWorkflow.journal.recover('imported');
      expect(firstBundle, isNotNull);
      final firstRunId = firstBundle!.provenance.importRunId;
      expect(firstBundle.provenance.sourceFingerprint, firstFingerprint);
      expect(
        firstBundle.schedule.months
            .expand((month) => month.days)
            .expand((day) => day.assignments),
        hasLength(1),
      );
      await closeImportRoute();

      // Recreate the application and its complete dependency graph while
      // retaining only the same device-local guest store and source fixtures.
      // This models a process restart rather than merely reopening a route.
      final repeatDependencies = AppDependencies(
        googleAuthService: auth,
        legacySettingsService: _FakeSettingsService(),
        excelReaderService: ExcelReaderService(
          filePicker: () async => pickedFiles.removeAt(0),
        ),
        guestGridScheduleStore: guestStorage,
      );
      await tester.pumpWidget(
        ShiftToolsApp(dependencies: repeatDependencies),
      );
      await tester.pumpAndSettle();

      // The exact same immutable file bytes are selected again after the
      // application/dependency graph is recreated. A repeated approval must
      // produce an explicit collision, never a duplicate canonical assignment.
      final secondReview = await openGuestReview();
      expect(
        secondReview.contextSnapshot.session.sourceFingerprint,
        firstFingerprint,
      );
      await confirmOneAssignment(secondReview);
      await tester.ensureVisible(find.text('ยืนยันรายการที่เลือกและบันทึก'));
      await tester.tap(find.text('ยืนยันรายการที่เลือกและบันทึก'));
      await pumpUntilVisible(find.textContaining('Assignment collision on'));
      expect(find.byType(GridRosterReviewPage), findsOneWidget);
      final unchangedScheduleResult = await repeatDependencies
          .guestGridScheduleRepository
          .findById('imported');
      final unchangedSchedule = unchangedScheduleResult.fold(
        onSuccess: (value) => value,
        onFailure: (_) => null,
      );
      expect(unchangedSchedule, isNotNull);
      expect(
        unchangedSchedule!.months
            .expand((month) => month.days)
            .expand((day) => day.assignments),
        hasLength(1),
      );
      final unchangedBundle = await repeatDependencies
          .createGridRosterImportWorkflow()
          .journal
          .recover('imported');
      expect(unchangedBundle, isNotNull);
      expect(unchangedBundle!.provenance.importRunId, firstRunId);
      expect(
        unchangedBundle.provenance.sourceFingerprint,
        firstFingerprint,
      );

      final failedReviewContext = tester.element(
        find.byType(GridRosterReviewPage),
      );
      Navigator.of(failedReviewContext).pop();
      await tester.pumpAndSettle();
      await closeImportRoute();

      // A changed source fingerprint creates a fresh review. Its assignment
      // remains unchecked until the reviewer explicitly approves it again.
      final changedReview = await openGuestReview();
      final changedFingerprint =
          changedReview.contextSnapshot.session.sourceFingerprint;
      expect(changedFingerprint, isNot(firstFingerprint));
      await confirmOneAssignment(changedReview);
      await tester.ensureVisible(find.text('ยืนยันรายการที่เลือกและบันทึก'));
      await tester.tap(find.text('ยืนยันรายการที่เลือกและบันทึก'));
      await pumpUntilVisible(find.text('บันทึกตารางเวรจาก Grid แล้ว'));
      await tester.pumpAndSettle();

      final changedScheduleResult = await repeatDependencies
          .guestGridScheduleRepository
          .findById('imported');
      final changedSchedule = changedScheduleResult.fold(
        onSuccess: (value) => value,
        onFailure: (_) => null,
      );
      expect(changedSchedule, isNotNull);
      expect(
        changedSchedule!.months
            .expand((month) => month.days)
            .expand((day) => day.assignments),
        hasLength(2),
      );
      final changedBundle = await repeatDependencies
          .createGridRosterImportWorkflow()
          .journal
          .recover('imported');
      expect(changedBundle, isNotNull);
      expect(changedBundle!.provenance.sourceFingerprint, changedFingerprint);
      expect(changedBundle.provenance.importRunId, isNot(firstRunId));
      expect(changedBundle.provenance.assignments, hasLength(1));
      final changedAssignmentDate =
          changedBundle.provenance.assignments.single.assignmentDate!;
      expect(
        [
          changedAssignmentDate.year,
          changedAssignmentDate.month,
          changedAssignmentDate.day,
        ],
        [2026, 7, 25],
      );

      final finalRestartedDependencies = AppDependencies(
        googleAuthService: auth,
        legacySettingsService: _FakeSettingsService(),
        guestGridScheduleStore: guestStorage,
      );
      final restartedScheduleResult = await finalRestartedDependencies
          .guestGridScheduleRepository
          .findById('imported');
      final restartedSchedule = restartedScheduleResult.fold(
        onSuccess: (value) => value,
        onFailure: (_) => null,
      );
      expect(restartedSchedule, isNotNull);
      expect(
        restartedSchedule!.months
            .expand((month) => month.days)
            .expand((day) => day.assignments),
        hasLength(2),
      );
      final restartedBundle = await finalRestartedDependencies
          .createGridRosterImportWorkflow()
          .journal
          .recover('imported');
      expect(restartedBundle, isNotNull);
      expect(
        restartedBundle!.provenance.sourceFingerprint,
        changedFingerprint,
      );
      expect(auth.isSignedIn, isFalse);
      await closeImportRoute();
      expect(tester.takeException(), isNull);
    },
  );

  test('authenticated workflow cannot write the guest namespace', () {
    final accountRepository = _FakeScheduleRepository();
    final dependencies = AppDependencies(
      googleAuthService: _FakeGoogleAuthService(),
      legacySettingsService: _FakeSettingsService(),
      scheduleRepository: accountRepository,
      guestGridScheduleStore: _MemoryScheduleKeyValueStore(),
    );

    final local = dependencies.createGridRosterImportWorkflow();
    final authenticated =
        dependencies.createAuthenticatedGridRosterImportWorkflow();

    expect(local.localOnly, isTrue);
    expect(
      local.scheduleRepository,
      same(dependencies.guestGridScheduleRepository),
    );
    expect(local.remoteJournalGateway, isNull);
    expect(local.sourceAnalysisClient, isNull);
    expect(local.templateCatalogService, isNull);

    expect(authenticated.localOnly, isFalse);
    expect(authenticated.scheduleRepository, same(accountRepository));
    expect(
      authenticated.scheduleRepository,
      isNot(same(dependencies.guestGridScheduleRepository)),
    );
  });

  test('composition root accepts feature dependency replacements', () {
    final reader = _FakeExcelReaderService();
    const importEngine = ImportEngine();
    final dependencies = AppDependencies(
      excelReaderService: reader,
      importEngine: importEngine,
    );

    final first = dependencies.createExcelImportController();
    final second = dependencies.createExcelImportController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    expect(first, isNot(same(second)));
    expect(dependencies.excelReaderService, same(reader));
    expect(dependencies.importEngine, same(importEngine));
  });

  test('composition root owns SCE top-level controller construction', () {
    final dependencies = AppDependencies.production();
    final schedule = Schedule(id: 'schedule', name: 'Schedule');

    final employees = dependencies.createEmployeeDirectoryController(schedule);
    final exchanges = dependencies.createShiftExchangeController();
    final otherEmployees = dependencies.createEmployeeDirectoryController(
      schedule,
    );
    final otherExchanges = dependencies.createShiftExchangeController();
    addTearDown(employees.dispose);
    addTearDown(exchanges.dispose);
    addTearDown(otherEmployees.dispose);
    addTearDown(otherExchanges.dispose);

    expect(employees.employees, isEmpty);
    expect(exchanges.requests, isEmpty);
    expect(otherEmployees, isNot(same(employees)));
    expect(otherExchanges, isNot(same(exchanges)));
  });

  test('composition root accepts an interface-only legacy service fake', () {
    final parser = _FakeRosterShiftParser();
    final dependencies = AppDependencies(shiftParser: parser);
    final controller = dependencies.createAppController();
    addTearDown(controller.dispose);

    expect(dependencies.shiftParser, same(parser));
    expect(dependencies.shiftParser, isA<RosterShiftParser>());
    expect(dependencies.shiftParser, isNot(isA<ShiftParser>()));
  });

  test('production rule registration comes from AppDependencies', () {
    final dependencies = AppDependencies.production();

    final service = dependencies.createScheduleValidationService();

    expect(service, isA<ScheduleValidationService>());
    expect(service.engine.rules.map((rule) => rule.id), [
      'duplicate-shifts',
      'missing-required-staff',
      'invalid-shift-duration',
      'empty-assignment',
    ]);
  });

  test('test environments can replace the production rule set', () {
    const customRule = WeekendRule(id: 'test-weekend');
    final dependencies = AppDependencies(scheduleRules: const [customRule]);

    final first = dependencies.createRuleEngine();
    final second = dependencies.createRuleEngine();

    expect(first, isNot(same(second)));
    expect(first.rules, [same(customRule)]);
    expect(second.rules, [same(customRule)]);
  });

  test('legacy production registration comes from AppDependencies', () {
    final dependencies = AppDependencies.production();

    final engine = dependencies.createLegacyRuleEngine();

    expect(engine.rules.map((rule) => rule.id), [
      'overlapping-shifts',
      'minimum-rest',
      'maximum-weekly-hours',
    ]);
  });

  test('test environments can replace legacy production rules', () {
    const customRule = legacy.MinimumRestRule(minimumRest: Duration(hours: 12));
    final dependencies = AppDependencies(
      legacyScheduleRules: const [customRule],
    );

    final engine = dependencies.createLegacyRuleEngine();

    expect(engine.rules, [same(customRule)]);
  });

  test('composition-root engines preserve registration order', () {
    const canonicalRules = [
      WeekendRule(id: 'first'),
      WeekendRule(id: 'second'),
    ];
    const legacyRules = [
      legacy.MinimumRestRule(),
      legacy.OverlappingShiftRule(),
    ];
    final dependencies = AppDependencies(
      scheduleRules: canonicalRules,
      legacyScheduleRules: legacyRules,
    );

    expect(dependencies.createRuleEngine().rules.map((rule) => rule.id), [
      'first',
      'second',
    ]);
    expect(dependencies.createLegacyRuleEngine().rules.map((rule) => rule.id), [
      'minimum-rest',
      'overlapping-shifts',
    ]);
  });

  test('legacy composition-root engine executes duplicate IDs once', () {
    final rule = _CountingLegacyRule();
    final dependencies = AppDependencies(legacyScheduleRules: [rule, rule]);

    final result = dependencies.createLegacyRuleEngine().evaluate(const []);

    expect(rule.executionCount, 1);
    expect(result.violations, isEmpty);
  });

  test(
    'direct validation service construction remains backward compatible',
    () {
      final service = ScheduleValidationService();

      expect(service.engine.rules, isEmpty);
    },
  );

  test('local Grid file intake is isolated from the authenticated Google Sheets workflow', () {
    final dependencies = AppDependencies.production();

    final local = dependencies.createGridRosterImportWorkflow();
    final authenticated =
        dependencies.createAuthenticatedGridRosterImportWorkflow();
    final guestTemplateControllerFactory =
        dependencies.createGridShiftTemplateController();
    final guestTemplateController = guestTemplateControllerFactory();
    addTearDown(guestTemplateController.dispose);

    expect(
      guestTemplateController.repository,
      same(dependencies.guestGridShiftTemplateRepository),
    );
    expect(local.localOnly, isTrue);
    expect(local.sourceAnalysisClient, isNull);
    expect(local.remoteJournalGateway, isNull);
    expect(local.scheduleRepository, same(dependencies.guestGridScheduleRepository));
    expect(dependencies.gridEmployeeRepository, isNot(same(dependencies.employeeRepository)));
    expect(dependencies.gridShiftTemplateRepository, isNot(same(dependencies.shiftTemplateRepository)));
    expect(dependencies.gridEmployeeDirectoryScopeService, isNull);

    expect(authenticated.localOnly, isFalse);
    expect(authenticated.scheduleRepository, same(dependencies.gridScheduleRepository));
    expect(
      authenticated.sourceAnalysisClient,
      same(dependencies.rosterAnalysisApiClient),
    );
    expect(
      authenticated.remoteJournalGateway,
      same(dependencies.gridRosterImportJournalGateway),
    );
  });

  test('Grid template factory resolves the active identity at invocation', () {
    final auth = _FakeGoogleAuthService();
    final accountTemplates = SharedPreferencesShiftTemplateRepository(
      storageKeyOverride: 'shift_tools.test_account.templates.v1',
    );
    final dependencies = AppDependencies(
      googleAuthService: auth,
      shiftTemplateRepository: accountTemplates,
    );

    final factory = dependencies.createGridShiftTemplateController();
    final guestController = factory();
    expect(
      guestController.repository,
      same(dependencies.guestGridShiftTemplateRepository),
    );
    guestController.dispose();

    auth.signedIn = true;
    final accountController = factory();
    expect(accountController.repository, same(accountTemplates));
    accountController.dispose();
  });

  test('composition root constructs the production ScheduleRepository', () {
    final dependencies = AppDependencies.production();

    expect(
      dependencies.scheduleRepository,
      isA<SharedPreferencesScheduleRepository>(),
    );
  });

  test('injected ScheduleRepository reaches imported controllers', () {
    final repository = _FakeScheduleRepository();
    final dependencies = AppDependencies(scheduleRepository: repository);
    final controller = dependencies.createImportedScheduleController(
      Schedule(id: 'imported', name: 'Imported'),
    );
    addTearDown(controller.dispose);

    expect(dependencies.scheduleRepository, same(repository));
    expect(controller.repository, same(repository));
  });

  test(
    'legacy AppController exposes an adapted view of its canonical schedule',
    () async {
      final repository = _FakeScheduleRepository();
      final dependencies = AppDependencies(scheduleRepository: repository);
      final controller = dependencies.createDemoAppController();
      repository.seed(controller.canonicalSchedule);
      addTearDown(controller.dispose);

      expect(controller.canonicalSchedule.id, 'legacy-runtime');
      expect(controller.canonicalSchedule.months, isNotEmpty);
      expect(controller.shifts, isNotEmpty);
      expect(
        () => controller.shifts.add(controller.shifts.first),
        throwsUnsupportedError,
      );

      final index = controller.shifts.indexWhere((shift) => !shift.generated);
      controller.updateShift(
        index,
        category: ShiftCategory.specialClinic,
        excluded: true,
      );
      await controller.flushSchedulePersistence();

      expect(controller.shifts[index].category, ShiftCategory.specialClinic);
      expect(controller.shifts[index].excluded, isTrue);
      expect(repository.saved, hasLength(1));
      expect(repository.saved.single, same(controller.canonicalSchedule));
      expect(
        controller.canonicalSchedule.months
            .expand((month) => month.days)
            .expand((day) => day.assignments)
            .any(
              (assignment) =>
                  assignment.shift.color ==
                  ShiftCategory.specialClinic.colorValue,
            ),
        isTrue,
      );
    },
  );

  test('legacy runtime repository is supplied by AppDependencies', () async {
    final repository = _FakeScheduleRepository();
    final dependencies = AppDependencies(scheduleRepository: repository);
    final controller = dependencies.createDemoAppController();
    repository.seed(controller.canonicalSchedule);
    addTearDown(controller.dispose);

    controller.updateShift(0, excluded: true);
    await controller.flushSchedulePersistence();

    expect(repository.saved, isNotEmpty);
    expect(repository.saved.last.id, 'legacy-runtime');
  });
}

class _FakeGoogleAuthService extends GoogleAuthService {
  int initializeCalls = 0;
  bool signedIn = false;

  @override
  bool get isSignedIn => signedIn;

  @override
  Future<void> initialize({String? webClientId}) async {
    initializeCalls++;
  }
}

class _FakeSettingsService extends SettingsService {
  int loadCalls = 0;

  @override
  Future<AppSettings> load() async {
    loadCalls++;
    return AppSettings.defaults().copyWith(refreshSeconds: 17);
  }
}

class _FakeExcelReaderService extends ExcelReaderService {}

ImportFile _guestWorkbookFile({int assignedDay = 24}) {
  final workbook = Excel.createExcel();
  workbook.rename('Sheet1', 'Roster');
  final roster = workbook['Roster'];
  roster
    ..appendRow([
      TextCellValue('เวรเช้า ประจำเดือน กรกฎาคม พ.ศ. 2569'),
    ])
    ..appendRow([
      TextCellValue('วันที่'),
      for (var day = 1; day <= 31; day++) IntCellValue(day),
    ])
    ..appendRow([
      TextCellValue('เวรเช้า'),
      for (var day = 1; day <= 31; day++)
        TextCellValue(day == assignedDay ? 'Anan' : ''),
    ]);

  return ImportFile(
    name: 'roster.xlsx',
    bytes: Uint8List.fromList(workbook.encode()!),
  );
}

class _FakeRosterShiftParser implements RosterShiftParser {
  @override
  List<Shift> parse({
    required List<SheetSnapshot> snapshots,
    required String targetName,
    Iterable<String> targetAliases = const [],
    required int year,
    required int month,
  }) {
    return const [];
  }
}

class _CountingLegacyRule implements legacy.ScheduleRule {
  int executionCount = 0;

  @override
  String get id => 'counting-rule';

  @override
  List<legacy.RuleViolation> evaluate(List<legacy.ScheduledShift> shifts) {
    executionCount += 1;
    return const [];
  }
}

class _FakeScheduleRepository extends InMemoryConditionalScheduleRepository {}

class _MemoryScheduleKeyValueStore
    implements EnumeratingScheduleKeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<Set<String>> getKeys() async => _values.keys.toSet();

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }
}
