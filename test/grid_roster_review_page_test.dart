import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_canonical_converter.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_review_session.dart';
import 'package:phakphum_calendar/features/employees/application/employee_directory_scope_service.dart';
import 'package:phakphum_calendar/features/shift_parser/application/monthly_roster_section_parser.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_template_catalog_service.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_section_context.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/normalized_cell.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_parser_input.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_region_candidate.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/presentation/pages/grid_roster_review_page.dart';

class _MemoryStore implements ScheduleKeyValueStore {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> remove(String key) async {}

  @override
  Future<void> setString(String key, String value) async {}
}

class _MemoryTemplateCatalogRepository
    implements RosterTemplateCatalogRepository {
  RosterTemplateCatalog catalog = RosterTemplateCatalog(const []);

  @override
  Future<RosterTemplateCatalog> load() async => catalog;

  @override
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog value) async {
    catalog = value;
    return catalog;
  }
}

void main() {
  testWidgets(
    'review page announces its route and summary and adapts to narrow and wide viewports',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sourceFingerprint = 'sha256:ri04-accessibility-responsive';
      final report = MonthlyRosterParseReport(
        sections: [
          MonthlyRosterSection(
            title: 'Accessibility roster',
            headerRowIndex: 0,
            assignments: const [],
            dateColumns: const [],
            rosterRows: const [],
          ),
        ],
        warnings: const [],
        sourceSheetCount: 1,
        sourceFingerprint: sourceFingerprint,
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: report,
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: sourceFingerprint,
        targetScheduleId: 'schedule-ri04-accessibility',
        targetScheduleRevision: 'absent:schedule-ri04-accessibility',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      final semantics = tester.ensureSemantics();
      addTearDown(semantics.dispose);

      Future<void> pumpAtWidth(double width) async {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 900),
                textScaler: TextScaler.linear(2),
              ),
              child: GridRosterReviewPage(
                workflow: workflow,
                contextSnapshot: GridRosterImportReviewContext(
                  session: session,
                  targetSchedule: Schedule(
                    id: 'schedule-ri04-accessibility',
                    name: 'Accessibility roster',
                  ),
                  targetExisted: false,
                ),
                employees: const [],
                shiftTemplates: const [],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpAtWidth(360);
      expect(
        find.bySemanticsLabel('หน้าตรวจสอบตารางเวรจากต้นฉบับ'),
        findsOneWidget,
      );
      final summaryFinder = find.bySemanticsLabel(
        'รายการเวรทั้งหมด 0 รายการ เลือกนำเข้า 0 รายการ',
      );
      expect(summaryFinder, findsOneWidget);
      expect(
        tester
            .getSemantics(summaryFinder)
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      final sectionHeading = find.bySemanticsLabel(
        RegExp('^Accessibility\\s+roster$'),
      );
      expect(sectionHeading, findsOneWidget);
      expect(
        tester
            .getSemantics(sectionHeading)
            .getSemanticsData()
            .flagsCollection
            .isHeader,
        isTrue,
      );
      expect(tester.takeException(), isNull);

      await pumpAtWidth(1440);
      expect(
        tester.getSize(
          find.byKey(const ValueKey('grid-roster-review-list')),
        ).width,
        1120,
      );
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'organization review scopes departments by server UUID, not local department ID',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sharedLocalDepartment = Department(
        id: 'same-local-id',
        code: 'LOCAL',
        name: 'Shared local department',
      );
      final employees = [
        const Employee(
          id: 'employee-one',
          employeeCode: '001',
          firstName: 'Alpha',
          lastName: 'One',
          nickname: '',
          department: sharedLocalDepartment,
          position: 'Staff',
          organizationDepartmentId: 'organization-department-one',
          organizationDepartmentCode: 'D1',
          organizationDepartmentName: 'Department One',
          organizationDepartmentIsActive: true,
        ),
        const Employee(
          id: 'employee-two',
          employeeCode: '002',
          firstName: 'Beta',
          lastName: 'Two',
          nickname: '',
          department: sharedLocalDepartment,
          position: 'Staff',
          organizationDepartmentId: 'organization-department-two',
          organizationDepartmentCode: 'D2',
          organizationDepartmentName: 'Department Two',
          organizationDepartmentIsActive: true,
        ),
      ];
      const sourceFingerprint = 'sha256:organization-department-context';
      final report = MonthlyRosterParseReport(
        sections: [
          MonthlyRosterSection(
            title: 'Organization context section',
            headerRowIndex: 0,
            assignments: [
              MonthlyRosterAssignment(
                sectionTitle: 'Organization context section',
                rowLabel: 'GEN',
                rowIndex: 1,
                workerName: 'Source Person',
                date: DateTime(2026, 12, 1),
                sourceCell: 'A2',
              ),
            ],
          ),
        ],
        warnings: const [],
        sourceFingerprint: sourceFingerprint,
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: report,
        employees: employees,
        shiftTemplates: const [
          ShiftTemplate(
            id: 'context-gen',
            code: 'GEN',
            name: 'GEN',
            shortName: 'GEN',
            startTime: Duration(hours: 8),
            endTime: Duration(hours: 16),
            color: 0xff123456,
            workingHours: 8,
          ),
        ],
        sourceFingerprint: sourceFingerprint,
        targetScheduleId: 'schedule-organization-context',
        targetScheduleRevision: 'absent:schedule-organization-context',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      final snapshot = EmployeeDirectoryScopeSnapshot(
        ownerNamespace: 'owner-1',
        organizationId: 'organization-1',
        employees: employees,
        directoryFingerprint: 'directory-fingerprint-1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(
                id: 'schedule-organization-context',
                name: 'Organization review',
              ),
              targetExisted: false,
            ),
            employees: employees,
            shiftTemplates: const [
              ShiftTemplate(
                id: 'context-gen',
                code: 'GEN',
                name: 'GEN',
                shortName: 'GEN',
                startTime: Duration(hours: 8),
                endTime: Duration(hours: 16),
                color: 0xff123456,
                workingHours: 8,
              ),
            ],
            employeeScopeSnapshot: snapshot,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.text('แยก Context ของ Section นี้');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      final contextId =
          GridRosterSectionContext.idFor(report.sections.single);
      final departmentDropdown = find.byKey(
        ValueKey('context-department-$contextId'),
      );
      await tester.ensureVisible(departmentDropdown);
      await tester.tap(departmentDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('D2 — Department Two').last);
      await tester.pumpAndSettle();

      expect(find.text('Alpha One'), findsNothing);
      expect(find.text('Beta Two'), findsOneWidget);
      final permittedEmployee = find.byKey(
        ValueKey('context-employee-$contextId-employee-two'),
      );
      expect(permittedEmployee, findsOneWidget);
      await tester.tap(permittedEmployee);
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(permittedEmployee).value,
        isTrue,
      );
      expect(
        find.text('รหัสแผนกองค์กร: organization-department-two'),
        findsOneWidget,
      );
      expect(find.text('รหัสแผนกส่วนตัว: same-local-id'), findsNothing);
    },
  );

  testWidgets('failed region split preserves the existing review decisions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final assignment = MonthlyRosterAssignment(
      sectionTitle: 'Existing source section',
      rowLabel: 'GEN',
      rowIndex: 2,
      workerName: 'Somchai',
      date: DateTime(2026, 11, 1),
      sourceCell: 'B3',
      spreadsheetId: 'book-1',
      sheetId: 7,
      sheetTitle: 'Sheet A',
      columnIndex: 1,
    );
    final invalidCells = [
      NormalizedCell(
        sheetId: 7,
        sheetTitle: 'Sheet A',
        a1: 'A1',
        rowIndex: 0,
        columnIndex: 0,
        text: 'not a roster',
        rawValue: 'not a roster',
      ),
    ];
    final candidates = [
      RosterRegionCandidate(
        id: 'invalid-region-a',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 0,
        startColumn: 0,
        endColumn: 0,
        sourceCells: invalidCells,
        evidence: const ['populated_source_cells'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
      RosterRegionCandidate(
        id: 'invalid-region-b',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 0,
        startColumn: 6,
        endColumn: 6,
        sourceCells: [
          NormalizedCell(
            sheetId: 7,
            sheetTitle: 'Sheet A',
            a1: 'G1',
            rowIndex: 0,
            columnIndex: 6,
            text: 'also not a roster',
            rawValue: 'also not a roster',
          ),
        ],
        evidence: const ['populated_source_cells'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'Existing source section',
          headerRowIndex: 1,
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 1),
          rowLabels: const ['GEN'],
          dateColumns: [
            MonthlyRosterDateColumn(
              columnIndex: 1,
              displayedDay: 1,
              date: DateTime(2026, 11, 1),
            ),
          ],
          rosterRows: const [
            MonthlyRosterRow(rowIndex: 2, label: 'GEN'),
          ],
          sourceSpreadsheetId: 'book-1',
          sourceSheetId: 7,
          sourceSheetTitle: 'Sheet A',
          assignments: [assignment],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:failed-region-split',
      regionCandidates: candidates,
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:failed-region-split',
      targetScheduleId: 'schedule-failed-region-split',
      targetScheduleRevision: 'absent:schedule-failed-region-split',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-failed-region-split',
              name: 'Failed region split review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final include = find.text('นำรายการนี้เข้า Schedule');
    await tester.ensureVisible(include);
    await tester.tap(include);
    await tester.pumpAndSettle();

    final regionHeading = find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await tester.ensureVisible(regionHeading);
    await tester.tap(regionHeading);
    await tester.pumpAndSettle();

    // Candidate tiles are lazy children of the expanded review list. Scroll
    // the actual list until each tile is mounted before interacting with it.
    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );
    for (final candidate in candidates) {
      // The tile title includes the sheet label before the candidate ID;
      // use a substring finder instead of widgetWithText's exact text match.
      final candidateTile = find.ancestor(
        of: find.textContaining(candidate.id),
        matching: find.byType(CheckboxListTile),
      );
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: candidateTile,
        dragOffset: const Offset(0, -160),
      );
      await tester.tap(candidateTile);
      await tester.pumpAndSettle();
    }
    final mergeAction = find.text('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (2)');
    await tester.ensureVisible(mergeAction);
    expect(mergeAction, findsOneWidget);
    await tester.tap(mergeAction);
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันรวมพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    // Cancel keeps the candidate selection intact and leaves the original
    // review decisions untouched.
    expect(
      find.text('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (2)'),
      findsOneWidget,
    );

    final splitAction = find.text('ยืนยันแยกทุกพื้นที่เป็น Section');
    await tester.ensureVisible(splitAction);
    await tester.tap(splitAction);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยืนยันแยกพื้นที่'));
    await tester.pumpAndSettle();

    expect(find.textContaining('แยกพื้นที่ไม่สำเร็จ'), findsOneWidget);
    final includeTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'นำรายการนี้เข้า Schedule'),
    );
    expect(includeTile.value, isTrue);
  });

  testWidgets('reviewer must confirm before splitting source regions into independent Sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    List<NormalizedCell> cellsFor({
      required int firstColumn,
      required String title,
      required String shiftLabel,
    }) {
      NormalizedCell cell(int row, int column, Object value) {
        final absoluteColumn = firstColumn + column;
        return NormalizedCell(
          sheetId: 7,
          sheetTitle: 'Sheet A',
          a1: '${String.fromCharCode(65 + absoluteColumn)}${row + 1}',
          rowIndex: row,
          columnIndex: absoluteColumn,
          text: value.toString(),
          rawValue: value,
        );
      }

      return [
        cell(0, 0, title),
        cell(1, 0, 'เวร'),
        cell(1, 1, 'จ'),
        cell(1, 2, 'อ'),
        cell(1, 3, 'พ'),
        cell(2, 0, 'วันที่'),
        cell(2, 1, '1'),
        cell(2, 2, '2'),
        cell(2, 3, '3'),
        cell(3, 0, shiftLabel),
        cell(3, 1, 'นาย ก'),
        cell(3, 2, 'นาย ข'),
        cell(3, 3, 'นาย ค'),
      ];
    }

    final firstCells = cellsFor(
      firstColumn: 0,
      title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'GEN',
    );
    final secondCells = cellsFor(
      firstColumn: 6,
      title: 'คลินิก A ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'คลินิก A',
    );
    final candidates = [
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c0-3',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 0,
        endColumn: 3,
        sourceCells: firstCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c6-9',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 6,
        endColumn: 9,
        sourceCells: secondCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
          headerRowIndex: 2,
          sourceSpreadsheetId: 'book-1',
          sourceSheetId: 7,
          sourceSheetTitle: 'Sheet A',
          sourceCells: [...firstCells, ...secondCells],
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
              rowLabel: 'GEN',
              rowIndex: 3,
              workerName: 'นาย ก',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B4',
              spreadsheetId: 'book-1',
              sheetId: 7,
              sheetTitle: 'Sheet A',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:region-split-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'split-roster.png',
        originalFingerprint: 'sha256:split-original',
        croppedFingerprint: 'sha256:region-split-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'split-observation',
          text: 'นาย ก',
          bounds: RosterSourceBounds(left: .10, top: .30, right: .25, bottom: .36),
        ),
      ],
      regionCandidates: candidates,
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:region-split-ui',
      targetScheduleId: 'schedule-region-split',
      targetScheduleRevision: 'absent:schedule-region-split',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-region-split',
              name: 'Region split review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );

    final includeAssignment = find.text('นำรายการนี้เข้า Schedule');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: includeAssignment,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment);
    await tester.pumpAndSettle();

    final sectionLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: sectionLayoutHeading,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final boundsCanvas = find.byKey(
      const ValueKey('roster-image-cell-bounds-canvas'),
    );
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: boundsCanvas,
      dragOffset: const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    // Drawing and normalized-coordinate behavior is covered by the dedicated
    // RosterImageCellBoundsEditor widget tests. This page test verifies that
    // the editor is attached to the selected source assignment.
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );
    final regionHeading = find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: regionHeading,
      // The region card precedes the assignment editor in the lazy list.
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(regionHeading);
    await tester.pumpAndSettle();

    final splitAction = find.text('ยืนยันแยกทุกพื้นที่เป็น Section');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: splitAction,
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(splitAction);
    await tester.pumpAndSettle();

    expect(find.text('ยืนยันแยกพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันแยกทุกพื้นที่เป็น Section'), findsOneWidget);
    expect(
      find.text('แยกเป็น Section อิสระแล้ว — กรุณาตรวจ Context ของแต่ละส่วน'),
      findsNothing,
    );

    await tester.tap(find.text('ยืนยันแยกทุกพื้นที่เป็น Section'));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันแยกพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยืนยันแยกพื้นที่'));
    await tester.pumpAndSettle();

    final segmentedStatus = find.text(
      'แยกเป็น Section อิสระแล้ว — กรุณาตรวจ Context ของแต่ละส่วน',
    );
    // Rebuilds may evict an expanded ListView child; re-open its stable
    // ExpansionTile before asserting the persistent split state.
    if (segmentedStatus.evaluate().isEmpty) {
      // The source-region card itself is a lazy list child. Mount it before
      // deciding whether its ExpansionTile needs to be reopened.
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: regionHeading,
        dragOffset: const Offset(0, 180),
      );
      if (segmentedStatus.evaluate().isEmpty) {
        await tester.tap(regionHeading);
        await tester.pumpAndSettle();
      }
    }
    expect(segmentedStatus, findsOneWidget);
    expect(
      find.textContaining('แยกพื้นที่เป็น 2 Section แล้ว'),
      findsOneWidget,
    );
    expect(find.textContaining('เวร ✓'), findsNothing);
    final replacementLayout = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: replacementLayout,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );
  });

  testWidgets('reviewer can merge selected source regions while retaining provenance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    List<NormalizedCell> cellsFor({
      required int firstColumn,
      required String title,
      required String shiftLabel,
    }) {
      NormalizedCell cell(int row, int column, Object value) {
        final absoluteColumn = firstColumn + column;
        return NormalizedCell(
          sheetId: 7,
          sheetTitle: 'Sheet A',
          a1: '${String.fromCharCode(65 + absoluteColumn)}${row + 1}',
          rowIndex: row,
          columnIndex: absoluteColumn,
          text: value.toString(),
          rawValue: value,
        );
      }

      return [
        cell(0, 0, title),
        cell(1, 0, 'เวร'),
        cell(1, 1, 'จ'),
        cell(1, 2, 'อ'),
        cell(1, 3, 'พ'),
        cell(2, 0, 'วันที่'),
        cell(2, 1, '1'),
        cell(2, 2, '2'),
        cell(2, 3, '3'),
        cell(3, 0, shiftLabel),
        cell(3, 1, 'นาย ก'),
        cell(3, 2, 'นาย ข'),
        cell(3, 3, 'นาย ค'),
      ];
    }

    final firstCells = cellsFor(
      firstColumn: 0,
      title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'GEN',
    );
    final secondCells = cellsFor(
      firstColumn: 6,
      title: 'คลินิก A ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'คลินิก A',
    );
    final candidates = [
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c0-3',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 0,
        endColumn: 3,
        sourceCells: firstCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c6-9',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 6,
        endColumn: 9,
        sourceCells: secondCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
          headerRowIndex: 2,
          sourceSpreadsheetId: 'book-1',
          sourceSheetId: 7,
          sourceSheetTitle: 'Sheet A',
          sourceCells: [...firstCells, ...secondCells],
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
              rowLabel: 'GEN',
              rowIndex: 3,
              workerName: 'นาย ก',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B4',
              spreadsheetId: 'book-1',
              sheetId: 7,
              sheetTitle: 'Sheet A',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:region-split-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'split-roster.png',
        originalFingerprint: 'sha256:split-original',
        croppedFingerprint: 'sha256:region-split-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'split-observation',
          text: 'นาย ก',
          bounds: RosterSourceBounds(left: .10, top: .30, right: .25, bottom: .36),
        ),
      ],
      regionCandidates: candidates,
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:region-split-ui',
      targetScheduleId: 'schedule-region-split',
      targetScheduleRevision: 'absent:schedule-region-split',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-region-split',
              name: 'Region split review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );

    final includeAssignment = find.text('นำรายการนี้เข้า Schedule');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: includeAssignment,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment);
    await tester.pumpAndSettle();

    final sectionLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: sectionLayoutHeading,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final boundsCanvas = find.byKey(
      const ValueKey('roster-image-cell-bounds-canvas'),
    );
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: boundsCanvas,
      dragOffset: const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    // Drawing and normalized-coordinate behavior is covered by the dedicated
    // RosterImageCellBoundsEditor widget tests. This page test verifies that
    // the editor is attached to the selected source assignment.
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );

    final regionHeading = find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: regionHeading,
      // The region card precedes the assignment editor in the lazy list.
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(regionHeading);
    await tester.pumpAndSettle();

    // Select the two source regions explicitly before merging them. The
    // candidate checkboxes are lazy children, so scroll until each is mounted.
    for (final candidate in candidates) {
      // The tile title includes the sheet label before the candidate ID;
      // use a substring finder instead of widgetWithText's exact text match.
      final candidateTile = find.ancestor(
        of: find.textContaining(candidate.id),
        matching: find.byType(CheckboxListTile),
      );
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: candidateTile,
        dragOffset: const Offset(0, -160),
      );
      await tester.tap(candidateTile);
      await tester.pumpAndSettle();
    }

    final mergeAction = find.text('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (2)');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: mergeAction,
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(mergeAction);
    await tester.pumpAndSettle();

    expect(find.text('ยืนยันรวมพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยืนยันรวมพื้นที่'));
    await tester.pumpAndSettle();

    final groupedStatus = find.text(
      'รวมพื้นที่ที่เลือกเป็นกลุ่มแล้ว — กรุณาตรวจ Context และพิกัดต้นฉบับ',
    );
    if (groupedStatus.evaluate().isEmpty) {
      // A setState after grouping may evict/collapse the lazy region card.
      // Bring the card into the list before reopening it for the durable-state
      // assertion; the grouping confirmation itself remains mandatory above.
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: regionHeading,
        dragOffset: const Offset(0, 180),
      );
      if (groupedStatus.evaluate().isEmpty) {
        await tester.tap(regionHeading);
        await tester.pumpAndSettle();
      }
    }
    expect(groupedStatus, findsOneWidget);
    expect(
      find.textContaining('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียวแล้ว'),
      findsOneWidget,
    );
    expect(find.textContaining('เวร ✓'), findsNothing);
    final replacementLayout = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: replacementLayout,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );
  });

  testWidgets('reviewer can configure a separate Context for each Section', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'Context section',
          headerRowIndex: 1,
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'Context section',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Somchai',
              date: DateTime(2026, 12, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceFingerprint: 'sha256:context-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [
        ShiftTemplate(
          id: 'context-gen',
          code: 'GEN',
          name: 'GEN',
          shortName: 'GEN',
          startTime: Duration(hours: 8),
          endTime: Duration(hours: 16),
          color: 0xff123456,
          workingHours: 8,
        ),
        ShiftTemplate(
          id: 'context-unrelated',
          code: 'XOPD',
          name: 'X-OPD',
          shortName: 'XOPD',
          startTime: Duration(hours: 9),
          endTime: Duration(hours: 17),
          color: 0xff654321,
          workingHours: 8,
        ),
      ],
      sourceFingerprint: 'sha256:context-ui',
      targetScheduleId: 'schedule-context-ui',
      targetScheduleRevision: 'absent:schedule-context-ui',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-context-ui',
              name: 'Context review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [
            ShiftTemplate(
              id: 'context-gen',
              code: 'GEN',
              name: 'GEN',
              shortName: 'GEN',
              startTime: Duration(hours: 8),
              endTime: Duration(hours: 16),
              color: 0xff123456,
              workingHours: 8,
            ),
            ShiftTemplate(
              id: 'context-unrelated',
              code: 'XOPD',
              name: 'X-OPD',
              shortName: 'XOPD',
              startTime: Duration(hours: 9),
              endTime: Duration(hours: 17),
              color: 0xff654321,
              workingHours: 8,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggle = find.text('แยก Context ของ Section นี้');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('ระบบปฏิทินของ Section'), findsOneWidget);
    expect(find.text('เขตเวลา'), findsOneWidget);
    expect(find.text('บุคลากรที่อนุญาตใน Section นี้'), findsOneWidget);
    expect(find.text('Template เวลาแบบตรงชื่อเวรต้นฉบับ (ไม่บังคับ)'), findsOneWidget);
    expect(find.text('GEN — GEN'), findsOneWidget);
    expect(find.text('XOPD — X-OPD'), findsNothing);
  });

  testWidgets('reviewer can explicitly confirm OCR header axes', (
    tester,
  ) async {
    final observations = [
      RosterSourceObservation(
        id: 'ocr-ui-1',
        text: '01/12/2569',
        bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'ocr-ui-2',
        text: '02/12/2569',
        bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'ocr-ui-3',
        text: 'Somchai',
        bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
      ),
      RosterSourceObservation(
        id: 'ocr-ui-4',
        text: 'D',
        bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.65, bottom: 0.41),
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'OCR section',
          headerRowIndex: 1,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 2),
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'OCR section',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Somchai',
              date: DateTime(2026, 12, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceObservations: observations,
      regionCandidates: const [
        RosterRegionCandidate(
          id: 'sheet-0:r0-2:c0-3',
          sheetId: 0,
          sheetTitle: 'OCR section',
          startRow: 0,
          endRow: 2,
          startColumn: 0,
          endColumn: 3,
          sourceCells: [],
          evidence: ['date_header_like_evidence'],
          blankColumnGaps: [2],
        ),
      ],
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:ocr-layout-ui',
      targetScheduleId: 'schedule-ocr-ui',
      targetScheduleRevision: 'absent:schedule-ocr-ui',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-ocr-ui',
              name: 'OCR review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sourceRegionHeading =
        find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await tester.ensureVisible(sourceRegionHeading);
    expect(sourceRegionHeading, findsOneWidget);

    final sectionLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await tester.scrollUntilVisible(
      sectionLayoutHeading,
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final observationSelector = find.text('เลือก Observation ที่อยู่ในขอบเขตนี้');
    await tester.ensureVisible(observationSelector);
    await tester.pumpAndSettle();
    await tester.tap(observationSelector);
    await tester.pumpAndSettle();

    for (final observationText in ['01/12/2569', '02/12/2569', 'Somchai', 'D']) {
      final observation = find.widgetWithText(CheckboxListTile, observationText);
      await tester.ensureVisible(observation);
      await tester.pumpAndSettle();
      await tester.tap(observation);
      await tester.pumpAndSettle();
    }

    final confirm = find.text('ยืนยัน Layout ของ Section นี้');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(confirm, findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    final orientationLabel = find.text('แนววันที่');
    await tester.ensureVisible(orientationLabel);
    await tester.pumpAndSettle();
    expect(orientationLabel, findsOneWidget);
    expect(find.text('วันที่ตามคอลัมน์'), findsOneWidget);
    expect(find.text('เลือกหัววันที่หลายระดับ'), findsOneWidget);
    expect(find.text('เลือกหัวบุคลากรหลายระดับ'), findsOneWidget);
  });

  testWidgets(
    'changing a Section OCR layout clears assignment evidence mapped under the old axes',
    (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final observations = [
        RosterSourceObservation(
          id: 'stale-date',
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: .10, top: .10, right: .30, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'stale-date-2',
          text: '02/12/2569',
          bounds: RosterSourceBounds(left: .60, top: .10, right: .80, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'stale-person',
          text: 'Somchai',
          bounds: RosterSourceBounds(left: .10, top: .35, right: .30, bottom: .41),
        ),
        RosterSourceObservation(
          id: 'stale-shift',
          text: 'D',
          bounds: RosterSourceBounds(left: .60, top: .35, right: .80, bottom: .41),
        ),
      ];
      final section = MonthlyRosterSection(
        title: 'OCR mapping invalidation',
        headerRowIndex: 1,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 2),
        assignments: [
          MonthlyRosterAssignment(
            sectionTitle: 'OCR mapping invalidation',
            rowLabel: 'GEN',
            rowIndex: 2,
            workerName: 'Somchai',
            date: DateTime(2026, 12, 1),
            sourceCell: 'B3',
          ),
        ],
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: MonthlyRosterParseReport(
          sections: [section],
          warnings: const [],
          sourceObservations: observations,
        ),
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: 'sha256:ocr-mapping-invalidation',
        targetScheduleId: 'schedule-ocr-mapping-invalidation',
        targetScheduleRevision: 'absent:schedule-ocr-mapping-invalidation',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(
                id: 'schedule-ocr-mapping-invalidation',
                name: 'OCR mapping invalidation',
              ),
              targetExisted: false,
            ),
            employees: const [],
            shiftTemplates: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sectionId = GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        section,
      );
      final layoutSelector = find.text('เลือก Observation ที่อยู่ในขอบเขตนี้');
      await tester.ensureVisible(layoutSelector);
      await tester.tap(layoutSelector);
      await tester.pumpAndSettle();
      for (final value in ['01/12/2569', '02/12/2569', 'Somchai', 'D']) {
        final item = find.widgetWithText(CheckboxListTile, value).first;
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      final confirm = find.text('ยืนยัน Layout ของ Section นี้');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      final include = find.text('นำรายการนี้เข้า Schedule');
      await tester.ensureVisible(include);
      await tester.tap(include);
      await tester.pumpAndSettle();

      final dateEvidence = find.text('หลักฐานวันที่ (0 ชิ้น)');
      await tester.ensureVisible(dateEvidence);
      await tester.tap(dateEvidence);
      await tester.pumpAndSettle();
      final mappedDate = find.widgetWithText(CheckboxListTile, '01/12/2569').last;
      await tester.ensureVisible(mappedDate);
      await tester.tap(mappedDate);
      await tester.pumpAndSettle();
      expect(find.text('หลักฐานวันที่ (1 ชิ้น)'), findsOneWidget);

      final orientation = find.byKey(
        ValueKey('ocr-layout-orientation-$sectionId'),
      );
      await tester.ensureVisible(orientation);
      await tester.tap(orientation);
      await tester.pumpAndSettle();
      await tester.tap(find.text('วันที่ตามแถว').last);
      await tester.pumpAndSettle();

      expect(find.text('หลักฐานวันที่ (0 ชิ้น)'), findsOneWidget);
    },
  );

  testWidgets(
    'OCR observations and orientation remain isolated between Sections',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final observations = [
        RosterSourceObservation(id: 'a-date-1', text: 'A date 1', bounds: RosterSourceBounds(left: .10, top: .10, right: .30, bottom: .16)),
        RosterSourceObservation(id: 'a-date-2', text: 'A date 2', bounds: RosterSourceBounds(left: .60, top: .10, right: .80, bottom: .16)),
        RosterSourceObservation(id: 'a-person', text: 'A person', bounds: RosterSourceBounds(left: .10, top: .35, right: .30, bottom: .41)),
        RosterSourceObservation(id: 'a-shift', text: 'A shift', bounds: RosterSourceBounds(left: .60, top: .35, right: .80, bottom: .41)),
        RosterSourceObservation(id: 'b-date-1', text: 'B date 1', bounds: RosterSourceBounds(left: .10, top: .55, right: .16, bottom: .70)),
        RosterSourceObservation(id: 'b-date-2', text: 'B date 2', bounds: RosterSourceBounds(left: .35, top: .55, right: .41, bottom: .70)),
        RosterSourceObservation(id: 'b-person', text: 'B person', bounds: RosterSourceBounds(left: .10, top: .80, right: .16, bottom: .95)),
        RosterSourceObservation(id: 'b-shift', text: 'B shift', bounds: RosterSourceBounds(left: .35, top: .80, right: .41, bottom: .95)),
      ];
      MonthlyRosterSection section(String title, String cell, int row) =>
          MonthlyRosterSection(
            title: title,
            headerRowIndex: row - 1,
            startDate: DateTime(2026, 12, 1),
            endDate: DateTime(2026, 12, 2),
            assignments: [
              MonthlyRosterAssignment(
                sectionTitle: title,
                rowLabel: title,
                rowIndex: row,
                workerName: title,
                date: DateTime(2026, 12, 1),
                sourceCell: cell,
              ),
            ],
          );
      final report = MonthlyRosterParseReport(
        sections: [section('Alpha context', 'B3', 2), section('Beta context', 'G8', 7)],
        warnings: const [],
        sourceObservations: observations,
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: report,
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: 'sha256:section-isolation',
        targetScheduleId: 'schedule-section-isolation',
        targetScheduleRevision: 'absent:schedule-section-isolation',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(id: 'schedule-section-isolation', name: 'Section isolation'),
              targetExisted: false,
            ),
            employees: const [],
            shiftTemplates: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selectors = find.text('เลือก Observation ที่อยู่ในขอบเขตนี้');
      await tester.scrollUntilVisible(selectors.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(selectors.at(0));
      await tester.pumpAndSettle();
      for (final value in ['A date 1', 'A date 2', 'A person', 'A shift']) {
        final item = find.widgetWithText(CheckboxListTile, value);
        await tester.scrollUntilVisible(item, 180, scrollable: find.byType(Scrollable).first);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await tester.scrollUntilVisible(selectors.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(selectors.at(1));
      await tester.pumpAndSettle();
      final crossSectionObservation = find.widgetWithText(CheckboxListTile, 'A date 1').last;
      await tester.scrollUntilVisible(crossSectionObservation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<CheckboxListTile>(crossSectionObservation).onChanged, isNull);

      for (final value in ['B date 1', 'B date 2', 'B person', 'B shift']) {
        final item = find.widgetWithText(CheckboxListTile, value).last;
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      final confirmations = find.text('ยืนยัน Layout ของ Section นี้');
      await tester.scrollUntilVisible(confirmations.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(confirmations.at(0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(confirmations.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(confirmations.at(1));
      await tester.pumpAndSettle();

      final alphaId = GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        session.sections[0].assessment.section,
      );
      final betaId = GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        session.sections[1].assessment.section,
      );
      final alphaOrientation = find.byKey(ValueKey('ocr-layout-orientation-$alphaId'));
      final betaOrientation = find.byKey(ValueKey('ocr-layout-orientation-$betaId'));
      await tester.scrollUntilVisible(alphaOrientation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<DropdownButtonFormField<GridRosterOcrLayoutOrientation>>(alphaOrientation).initialValue,
          GridRosterOcrLayoutOrientation.datesAcrossColumns);
      await tester.scrollUntilVisible(betaOrientation, 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(betaOrientation);
      await tester.pumpAndSettle();
      await tester.tap(find.text('วันที่ตามแถว').last);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(alphaOrientation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<DropdownButtonFormField<GridRosterOcrLayoutOrientation>>(alphaOrientation).initialValue,
          GridRosterOcrLayoutOrientation.datesAcrossColumns);
      await tester.scrollUntilVisible(betaOrientation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<DropdownButtonFormField<GridRosterOcrLayoutOrientation>>(betaOrientation).initialValue,
          GridRosterOcrLayoutOrientation.datesDownRows);

      // Header axes are independently selected and persisted per Section.
      final dateGroups = find.text('เลือกหัววันที่หลายระดับ');
      await tester.scrollUntilVisible(dateGroups.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(dateGroups.at(0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(dateGroups.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(dateGroups.at(1));
      await tester.pumpAndSettle();

      final employeeGroups = find.text('เลือกหัวบุคลากรหลายระดับ');
      await tester.scrollUntilVisible(employeeGroups.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(employeeGroups.at(0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(employeeGroups.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(employeeGroups.at(1));
      await tester.pumpAndSettle();

      final alphaDateHeader0 = find.byKey(ValueKey('ocr-date-header-$alphaId-0'));
      final alphaDateHeader1 = find.byKey(ValueKey('ocr-date-header-$alphaId-1'));
      final alphaEmployeeHeader = find.byKey(ValueKey('ocr-employee-header-$alphaId-0'));
      final betaDateHeader = find.byKey(ValueKey('ocr-date-header-$betaId-0'));
      final betaEmployeeHeader = find.byKey(ValueKey('ocr-employee-header-$betaId-0'));
      for (final header in [
        alphaDateHeader0,
        alphaDateHeader1,
        alphaEmployeeHeader,
        betaDateHeader,
        betaEmployeeHeader,
      ]) {
        await tester.scrollUntilVisible(header, 180, scrollable: find.byType(Scrollable).first);
        await tester.tap(header);
        await tester.pumpAndSettle();
      }

      expect(tester.widget<CheckboxListTile>(alphaDateHeader0).value, isTrue);
      expect(tester.widget<CheckboxListTile>(alphaDateHeader1).value, isTrue);
      expect(tester.widget<CheckboxListTile>(alphaEmployeeHeader).value, isTrue);
      expect(tester.widget<CheckboxListTile>(betaDateHeader).value, isTrue);
      expect(tester.widget<CheckboxListTile>(betaEmployeeHeader).value, isTrue);
    },
  );

  testWidgets('all Grid assignments start excluded until reviewer opts in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN November 2026',
          headerRowIndex: 1,
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN November 2026',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Somchai Example',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const ['Broken worksheet could not be read.'],
      sourceSheetCount: 2,
      sourceFingerprint: 'sha256:source-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'sha256:original-ui',
        croppedFingerprint: 'sha256:source-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'ocr-1',
          text: 'Employee',
          bounds: RosterSourceBounds(left: 0.05, top: 0.10, right: 0.20, bottom: 0.16),
        ),
        RosterSourceObservation(
          id: 'ocr-2',
          text: '01/11/2569',
          bounds: RosterSourceBounds(left: 0.45, top: 0.10, right: 0.60, bottom: 0.16),
        ),
        RosterSourceObservation(
          id: 'ocr-3',
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.052, top: 0.30, right: 0.19, bottom: 0.36),
        ),
        RosterSourceObservation(
          id: 'ocr-4',
          text: 'N',
          bounds: RosterSourceBounds(left: 0.452, top: 0.30, right: 0.50, bottom: 0.36),
        ),
      ],
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-1',
              name: 'November roster',
            ),
            targetExisted: false,
          ),
          employees: const [_employee],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The reviewer field is in the first lazy ListView item. Assert it
    // while that item is still built, before scrolling to later assignments.
    expect(find.text('รหัสหรือชื่อผู้ตรวจสอบ'), findsOneWidget);

    // Warning cards and assignment rows are separate lazy ListView children.
    // Bring each source-backed item into the viewport before asserting it;
    // off-screen children may be disposed by the sliver.
    final warning = find.text('Broken worksheet could not be read.');
    await tester.ensureVisible(warning);
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(
      find.textContaining('พิกัดกลับสู่ภาพต้นฉบับ: ยังไม่ทราบ'),
      findsOneWidget,
    );

    // The OCR provenance and image-lineage cards add content before the
    // assignment list. Bring the assignment checkbox into the viewport
    // before querying its widget.
    final assignmentTitle = find.text('นำรายการนี้เข้า Schedule');
    await tester.scrollUntilVisible(
      assignmentTitle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final checkboxFinder = find.byWidgetPredicate(
      (widget) =>
          widget is CheckboxListTile &&
          widget.title is Text &&
          (widget.title as Text).data == 'นำรายการนี้เข้า Schedule',
    );
    final checkbox = tester.widget<CheckboxListTile>(checkboxFinder);
    expect(checkbox.value, isFalse);
    expect(find.text('นำรายการนี้เข้า Schedule'), findsOneWidget);
    expect(find.text('OCR Layout / Region ของ Section นี้'), findsOneWidget);
    expect(find.text('เลือก Observation ที่อยู่ในขอบเขตนี้'), findsOneWidget);
    final cellRoleLabel = find.text('บทบาทของเซลล์ที่กำลังกำหนดกรอบ');
    await tester.ensureVisible(cellRoleLabel);
    await tester.pumpAndSettle();
    expect(cellRoleLabel, findsOneWidget);
    expect(find.byKey(const ValueKey('roster-image-cell-bounds-canvas')), findsOneWidget);
    final imageEvidenceHeading = find.text('หลักฐานแหล่งที่มาของภาพ');
    await tester.scrollUntilVisible(imageEvidenceHeading, 180, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    // A reverse scroll can leave the title at the very top edge, behind
    // the fixed AppBar. Move it into the unobstructed viewport before tap.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 96));
    await tester.pumpAndSettle();
    await tester.tap(imageEvidenceHeading);
    await tester.pumpAndSettle();
    expect(find.text('Original image fingerprint'), findsOneWidget);
    expect(find.text('Cropped image fingerprint'), findsOneWidget);

    final includeAssignment = find.byWidgetPredicate(
      (widget) =>
          widget is CheckboxListTile &&
          widget.title is Text &&
          (widget.title as Text).data == 'นำรายการนี้เข้า Schedule',
    );
    await tester.ensureVisible(includeAssignment);
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('ยังไม่มีเวลาที่ยืนยันได้สำหรับชื่อเวรต้นฉบับนี้: GEN'),
      findsOneWidget,
    );
    expect(
      find.text('Template เวลา (ไม่บังคับ)'),
      findsOneWidget,
    );
    expect(find.text('เวลาเริ่ม (HH:mm)'), findsOneWidget);
    expect(find.text('เวลาสิ้นสุด (HH:mm)'), findsOneWidget);
    expect(
      find.textContaining('ชื่อเวรใน Schedule จะคงตามต้นฉบับ'),
      findsOneWidget,
    );
  });

  testWidgets('alias suggestions never preselect an employee', (tester) async {
    final aliasEmployee = _employee.copyWith(
      alternateNames: 'Former Name',
    );
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN November 2026',
          headerRowIndex: 1,
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN November 2026',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Former Name',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:source-alias-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: [aliasEmployee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-alias-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-1',
              name: 'November roster',
            ),
            targetExisted: false,
          ),
          employees: [aliasEmployee],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ชื่อจากต้นฉบับ: Former Name'), findsOneWidget);
    expect(
      find.text('คำแนะนำพนักงาน: ${aliasEmployee.displayName}'),
      findsOneWidget,
    );
    final checkboxFinder = find.byWidgetPredicate(
      (widget) =>
          widget is CheckboxListTile &&
          widget.title is Text &&
          (widget.title as Text).data == 'นำรายการนี้เข้า Schedule',
    );
    // The fixed commit bar occupies the bottom of the test viewport. Bring
    // the assignment control fully into the ListView's visible area before
    // tapping; otherwise the tap can land on the commit bar underneath it.
    await tester.ensureVisible(checkboxFinder);
    await tester.pumpAndSettle();

    final checkbox = tester.widget<CheckboxListTile>(checkboxFinder);
    expect(checkbox.value, isFalse);
    expect(checkbox.onChanged, isNotNull);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    await tester.tap(checkboxFinder);
    await tester.pumpAndSettle();

    // Each opted-in assignment has two independent controls: employee
    // resolution and shift-template resolution. Scope this assertion to the
    // employee field instead of assuming the card contains only one dropdown.
    final employeeDropdownFinder = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == 'ยืนยันพนักงาน',
    );
    expect(employeeDropdownFinder, findsOneWidget);
    var dropdown = tester.widget<DropdownButtonFormField<String>>(
      employeeDropdownFinder,
    );
    expect(dropdown.initialValue, isNull);

    await tester.tap(employeeDropdownFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text(aliasEmployee.displayName).last);
    await tester.pumpAndSettle();

    dropdown = tester.widget<DropdownButtonFormField<String>>(
      employeeDropdownFinder,
    );
    expect(dropdown.initialValue, aliasEmployee.id);
  });

  testWidgets('reviewer can reparse a section with an explicit date orientation', (
    tester,
  ) async {
    List<NormalizedCell> row(int rowIndex, List<Object?> values) => [
      for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
        if (values[columnIndex] != null)
          NormalizedCell(
            sheetId: 1,
            sheetTitle: 'X-OPD',
            a1: '',
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: values[columnIndex] is String
                ? values[columnIndex] as String
                : null,
            rawValue: values[columnIndex],
          ),
    ];
    final sourceCells = [
      ...row(0, [null, 'เวรเช้า', 'เวรบ่าย']),
      ...row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
      for (var day = 1; day <= 7; day++)
        ...row(day + 1, [day, 'Somchai Example', 'Somsri Example']),
    ];
    final section = MonthlyRosterSection(
      title: 'Ambiguous roster layout',
      headerRowIndex: 0,
      orientation: RosterGridOrientation.datesAcrossColumns,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 7),
      sourceSpreadsheetId: 'spreadsheet-1',
      sourceSheetId: 1,
      sourceSheetTitle: 'X-OPD',
      sourceCells: sourceCells,
      assignments: const [],
    );
    final report = MonthlyRosterParseReport(
      sections: [section],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:orientation-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:orientation-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-1',
              name: 'November roster',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final orientationField =
        find.byType(DropdownButtonFormField<RosterGridOrientation>);
    expect(orientationField, findsOneWidget);
    await tester.ensureVisible(orientationField);
    await tester.pumpAndSettle();
    await tester.tap(orientationField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('วันที่เรียงตามแถว').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('เปลี่ยนแนววันที่และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('ชื่อจากต้นฉบับ: Somchai Example'), findsNWidgets(7));
    expect(find.text('ชื่อจากต้นฉบับ: Somsri Example'), findsNWidgets(7));
  });


  testWidgets('date anomaly choices are isolated by source worksheet', (
    tester,
  ) async {
    MonthlyRosterSection section({
      required String title,
      required int sheetId,
    }) => MonthlyRosterSection(
      title: title,
      headerRowIndex: 1,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      sourceSpreadsheetId: 'spreadsheet-1',
      sourceSheetId: sheetId,
      sourceSheetTitle: title,
      dateAnomalies: const [
        MonthlyRosterDateAnomaly(
          code: 'duplicate_day',
          columnIndex: 18,
          displayedDay: 30,
          message: 'พบเลขวันที่ 30 ซ้ำในช่วงวันที่ของส่วนนี้',
        ),
      ],
      assignments: const [],
    );

    final report = MonthlyRosterParseReport(
      sections: [
        section(title: 'X-OPD A', sheetId: 1),
        section(title: 'X-OPD B', sheetId: 2),
      ],
      warnings: const [],
      sourceSheetCount: 2,
      sourceFingerprint: 'sha256:source-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(id: 'schedule-1', name: 'November roster'),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.descendant(
        of: find.byKey(const ValueKey('grid-roster-review-list')),
        matching: find.byType(Scrollable),
      ).first;
    final choices = find.text('เลือกวิธีจัดการ');
    expect(choices, findsOneWidget);
    await tester.scrollUntilVisible(
      choices,
      200,
      scrollable: scrollable,
    );
    await tester.ensureVisible(choices);
    await tester.pumpAndSettle();

    await tester.tap(choices.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ข้าม Section นี้ทั้งส่วน'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('X-OPD B'),
      250,
      scrollable: scrollable,
    );
    final secondChoices = find.text('เลือกวิธีจัดการ');
    await tester.ensureVisible(secondChoices);
    await tester.pumpAndSettle();
    await tester.tap(secondChoices);
    await tester.pumpAndSettle();
    await tester.tap(find.text('กลับไปแก้ไฟล์ต้นฉบับและนำเข้าใหม่'));
    await tester.pumpAndSettle();

    await _dragListUntilTextExists(
      tester,
      list: find.byKey(const ValueKey('grid-roster-review-list')),
      target: find.text('X-OPD A'),
      dragOffset: const Offset(0, 500),
    );
    expect(
      find.textContaining('ข้าม Section นี้ทั้งส่วน จะไม่นำรายการเวร'),
      findsOneWidget,
    );
    await _dragListUntilTextExists(
      tester,
      list: find.byKey(const ValueKey('grid-roster-review-list')),
      target: find.text('X-OPD B'),
      dragOffset: const Offset(0, -500),
    );
    expect(
      find.textContaining('กลับไปแก้ไฟล์ต้นฉบับและนำเข้าใหม่ — ยังบันทึก'),
      findsOneWidget,
    );
  });

  testWidgets('reviewer can correct multiple source-backed date columns sequentially and revalidate', (
    tester,
  ) async {
    List<NormalizedCell> row(int rowIndex, List<Object?> values) => [
      for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
        if (values[columnIndex] != null)
          NormalizedCell(
            sheetId: 1,
            sheetTitle: 'X-OPD',
            a1: '',
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: values[columnIndex] is String
                ? values[columnIndex] as String
                : null,
            rawValue: values[columnIndex],
          ),
    ];
    final parsed = const MonthlyRosterSectionParser().parse(
      ShiftParserInput(
        spreadsheetId: 'spreadsheet-1',
        spreadsheetTitle: 'Roster',
        sheetId: 1,
        sheetTitle: 'X-OPD',
        timeZone: 'Asia/Bangkok',
        cells: [
          ...row(0, ['GEN 1 พฤศจิกายน 2569 - 8 พฤศจิกายน 2569']),
          ...row(1, ['วันที่', 1, 2, 3, 4, 4, 6, 6, 8]),
          ...row(2, ['GEN', 'ก', null, null, null, 'ข', null, 'ค', null]),
        ],
      ),
    );
    final parsedSection = parsed.sections.single;
    expect(parsedSection.sourceCells, isNotEmpty);
    expect(parsedSection.startDate, DateTime(2026, 11, 1));
    expect(parsedSection.endDate, DateTime(2026, 11, 8));
    expect(
      parsedSection.dateAnomalies.any((anomaly) => anomaly.columnIndex == 5),
      isTrue,
    );
    final report = MonthlyRosterParseReport(
      sections: parsed.sections,
      warnings: parsed.warnings,
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:source-correction-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'correction-roster.png',
        originalFingerprint: 'sha256:correction-original',
        croppedFingerprint: 'sha256:source-correction-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'correction-date-1',
          text: '01/11/2569',
          bounds: RosterSourceBounds(left: .10, top: .10, right: .20, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'correction-date-2',
          text: '02/11/2569',
          bounds: RosterSourceBounds(left: .25, top: .10, right: .35, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'correction-person',
          text: 'Somchai',
          bounds: RosterSourceBounds(left: .10, top: .30, right: .25, bottom: .36),
        ),
        RosterSourceObservation(
          id: 'correction-shift',
          text: 'ก',
          bounds: RosterSourceBounds(left: .25, top: .30, right: .35, bottom: .36),
        ),
      ],
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-correction-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(id: 'schedule-1', name: 'November roster'),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );

    final includeAssignment = find.text('นำรายการนี้เข้า Schedule');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: includeAssignment,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment.first);
    await tester.pumpAndSettle();

    // Sections are lazy children. Resolve a live Scrollable for each move;
    // date correction rebuilds the ListView between review steps.
    final anomalyHeading = find.text('พบจุดผิดในหัวตารางวันที่');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: anomalyHeading,
      dragOffset: const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    final ocrLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: ocrLayoutHeading,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final boundsCanvas = find.byKey(
      const ValueKey('roster-image-cell-bounds-canvas'),
    );
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: boundsCanvas,
      dragOffset: const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );

    final firstCorrectionAction = find.byKey(
      const ValueKey('grid-roster-correct-date-1-1-5-duplicate_day'),
    );
    expect(firstCorrectionAction, findsOneWidget);
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: firstCorrectionAction,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(firstCorrectionAction);
    await tester.pumpAndSettle();

    await tester.tap(find.text('5').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ใช้วันที่นี้และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('พบจุดผิดในหัวตารางวันที่'), findsOneWidget);
    // The second duplicate belongs to source column 8 (zero-based 7).
    // Target its stable source-coordinate key rather than relying on widget
    // order among identical action labels.
    final secondCorrectionAction = find.byKey(
      const ValueKey('grid-roster-correct-date-1-1-7-duplicate_day'),
    );
    expect(secondCorrectionAction, findsOneWidget);
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: secondCorrectionAction,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(secondCorrectionAction);
    await tester.pumpAndSettle();

    await tester.tap(find.text('7').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ใช้วันที่นี้และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('พบจุดผิดในหัวตารางวันที่'), findsNothing);
    expect(find.textContaining('2026-11-05'), findsOneWidget);
    expect(find.textContaining('2026-11-07'), findsOneWidget);
    expect(find.text('กำหนดวันที่คอลัมน์นี้'), findsNothing);
  });
  testWidgets('reviewer can correct a vertical date row and rebuild assignments', (
    tester,
  ) async {
    List<NormalizedCell> row(int rowIndex, List<Object?> values) => [
      for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
        if (values[columnIndex] != null)
          NormalizedCell(
            sheetId: 1,
            sheetTitle: 'Vertical',
            a1: '',
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: values[columnIndex] is String
                ? values[columnIndex] as String
                : null,
            rawValue: values[columnIndex],
          ),
    ];
    final parsed = const MonthlyRosterSectionParser().parse(
      ShiftParserInput(
        spreadsheetId: 'spreadsheet-vertical',
        spreadsheetTitle: 'Roster',
        sheetId: 1,
        sheetTitle: 'พฤศจิกายน 2569',
        timeZone: 'Asia/Bangkok',
        cells: [
          ...row(0, [null, 'เวรเช้า']),
          ...row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
          ...row(2, [1, 'นาย ก']),
          ...row(3, [2, 'นาย ข']),
          ...row(4, [2, 'นาย ค']),
          ...row(5, [4, 'นาย ง']),
          ...row(6, [5, 'นาย จ']),
          ...row(7, [6, 'นาย ฉ']),
          ...row(8, [7, 'นาย ช']),
        ],
      ),
    );
    final section = parsed.sections.single;
    expect(section.dateAnomalies, hasLength(1));
    expect(section.dateAnomalies.single.rowIndex, 4);
    final report = MonthlyRosterParseReport(
      sections: parsed.sections,
      warnings: parsed.warnings,
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:vertical-correction-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:vertical-correction-ui',
      targetScheduleId: 'schedule-vertical',
      targetScheduleRevision: 'absent:schedule-vertical',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-vertical',
              name: 'Vertical roster',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );
    final reviewScrollable = find.descendant(
      of: reviewList,
      matching: find.byType(Scrollable),
    ).first;
    final anomalyHeading = find.text('พบจุดผิดในหัวตารางวันที่');
    await tester.scrollUntilVisible(
      anomalyHeading,
      200,
      scrollable: reviewScrollable,
    );
    await tester.pumpAndSettle();
    final correction = find.byKey(
      const ValueKey('grid-roster-correct-date-1-2-4-duplicate_date'),
    );
    expect(correction, findsOneWidget);
    await tester.ensureVisible(correction);
    await tester.pumpAndSettle();
    await tester.tap(correction);
    await tester.pumpAndSettle();

    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ใช้วันที่นี้และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('พบจุดผิดในหัวตารางวันที่'), findsNothing);
    expect(find.text('กำหนดวันที่แถวนี้'), findsNothing);
  });
  testWidgets(
    'personal layout templates are suggestions and require explicit approval',
    (tester) async {
      final repository = _MemoryTemplateCatalogRepository();
      final service = RosterTemplateCatalogService(
        userNamespaceProvider: () => 'authenticated-user-a',
        repositoryFactory: (_) => repository,
        clock: () => DateTime.utc(2026, 12, 9, 12),
      );
      final section = MonthlyRosterSection(
        title: 'GEN layout',
        headerRowIndex: 8,
        assignments: const [],
        dateColumns: [
          MonthlyRosterDateColumn(
            columnIndex: 4,
            displayedDay: 1,
            date: DateTime(2026, 12, 1),
          ),
          MonthlyRosterDateColumn(
            columnIndex: 5,
            displayedDay: 2,
            date: DateTime(2026, 12, 2),
          ),
        ],
        rosterRows: const [
          MonthlyRosterRow(rowIndex: 10, columnIndex: 2, label: 'เวรเช้า'),
          MonthlyRosterRow(rowIndex: 11, columnIndex: 2, label: 'เวรดึก'),
        ],
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: MonthlyRosterParseReport(
          sections: [section],
          warnings: const [],
        ),
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: 'sha256:personal-template-ui',
        targetScheduleId: 'schedule-template-ui',
        targetScheduleRevision: 'absent:schedule-template-ui',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
        templateCatalogService: service,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(
                id: 'schedule-template-ui',
                name: 'Template UI',
              ),
              targetExisted: false,
            ),
            employees: const [],
            shiftTemplates: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Template ส่วนตัว (ใช้เป็นคำแนะนำเท่านั้น)'),
        findsOneWidget,
      );
      final saveLayout = find.text('บันทึกโครงสร้างนี้เป็น Template ส่วนตัว');
      final reviewList = find.byKey(
        const ValueKey('grid-roster-review-list'),
      );
      final reviewScrollable = find.descendant(
        of: reviewList,
        matching: find.byType(Scrollable),
      ).first;

      Future<void> openTemplateDialog() async {
        await tester.scrollUntilVisible(
          saveLayout,
          240,
          scrollable: reviewScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveLayout);
        await tester.pumpAndSettle();
        expect(
          find.text('บันทึก Layout เป็น Template ส่วนตัว'),
          findsOneWidget,
        );
      }

      // Exercise the reverse route transition and controller disposal before
      // reopening the dialog and completing the explicitly approved save.
      await openTemplateDialog();
      await tester.tap(find.text('ยกเลิก'));
      await tester.pumpAndSettle();
      expect(repository.catalog.templates, isEmpty);

      await openTemplateDialog();
      final approval = find.text(
        'ยืนยันว่าตรวจโครงสร้างจากต้นฉบับนี้แล้ว '
        'และอนุญาตให้บันทึกไว้ในขอบเขต Template ที่เลือก',
      );
      await tester.tap(approval);
      await tester.pumpAndSettle();
      await tester.tap(find.text('บันทึก Template'));
      await tester.pumpAndSettle();

      expect(repository.catalog.templates, hasLength(1));
      expect(
        find.text('บันทึก Template แล้ว: GEN layout'),
        findsOneWidget,
      );
    },
  );
}

Future<void> _dragListUntilTextExists(
  WidgetTester tester, {
  required Finder list,
  required Finder target,
  required Offset dragOffset,
  int maxAttempts = 20,
}) async {
  for (var attempt = 0;
      attempt < maxAttempts && target.evaluate().isEmpty;
      attempt++) {
    await tester.drag(list, dragOffset);
    await tester.pumpAndSettle();
  }
  expect(target, findsWidgets);
  // Wait until the lazy child is built before asking Flutter to reveal it.
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
}

class _UnusedScheduleRepository implements ScheduleRepository {
  @override
  Future<Result<Schedule?>> findById(String id) async => const Success(null);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(String scheduleId, DateTime month) async =>
      const Success(null);

  @override
  Future<Result<Schedule>> save(Schedule schedule) async => Success(schedule);

  @override
  Future<Result<void>> delete(String id) async => const Success(null);
}

const _department = Department(id: 'd1', code: 'D1', name: 'Department');
const _employee = Employee(
  id: 'employee-1',
  employeeCode: '001',
  firstName: 'Somchai',
  lastName: 'Example',
  nickname: 'Chai',
  department: _department,
  position: 'Staff',
);),
      );
      expect(sectionHeading, findsOneWidget);
      expect(
        tester
            .getSemantics(sectionHeading)
            .getSemanticsData()
            .flagsCollection
            .isHeader,
        isTrue,
      );
      expect(tester.takeException(), isNull);

      await pumpAtWidth(1440);
      expect(
        tester.getSize(
          find.byKey(const ValueKey('grid-roster-review-list')),
        ).width,
        1120,
      );
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'organization review scopes departments by server UUID, not local department ID',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const sharedLocalDepartment = Department(
        id: 'same-local-id',
        code: 'LOCAL',
        name: 'Shared local department',
      );
      final employees = [
        const Employee(
          id: 'employee-one',
          employeeCode: '001',
          firstName: 'Alpha',
          lastName: 'One',
          nickname: '',
          department: sharedLocalDepartment,
          position: 'Staff',
          organizationDepartmentId: 'organization-department-one',
          organizationDepartmentCode: 'D1',
          organizationDepartmentName: 'Department One',
          organizationDepartmentIsActive: true,
        ),
        const Employee(
          id: 'employee-two',
          employeeCode: '002',
          firstName: 'Beta',
          lastName: 'Two',
          nickname: '',
          department: sharedLocalDepartment,
          position: 'Staff',
          organizationDepartmentId: 'organization-department-two',
          organizationDepartmentCode: 'D2',
          organizationDepartmentName: 'Department Two',
          organizationDepartmentIsActive: true,
        ),
      ];
      const sourceFingerprint = 'sha256:organization-department-context';
      final report = MonthlyRosterParseReport(
        sections: [
          MonthlyRosterSection(
            title: 'Organization context section',
            headerRowIndex: 0,
            assignments: [
              MonthlyRosterAssignment(
                sectionTitle: 'Organization context section',
                rowLabel: 'GEN',
                rowIndex: 1,
                workerName: 'Source Person',
                date: DateTime(2026, 12, 1),
                sourceCell: 'A2',
              ),
            ],
          ),
        ],
        warnings: const [],
        sourceFingerprint: sourceFingerprint,
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: report,
        employees: employees,
        shiftTemplates: const [
          ShiftTemplate(
            id: 'context-gen',
            code: 'GEN',
            name: 'GEN',
            shortName: 'GEN',
            startTime: Duration(hours: 8),
            endTime: Duration(hours: 16),
            color: 0xff123456,
            workingHours: 8,
          ),
        ],
        sourceFingerprint: sourceFingerprint,
        targetScheduleId: 'schedule-organization-context',
        targetScheduleRevision: 'absent:schedule-organization-context',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      final snapshot = EmployeeDirectoryScopeSnapshot(
        ownerNamespace: 'owner-1',
        organizationId: 'organization-1',
        employees: employees,
        directoryFingerprint: 'directory-fingerprint-1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(
                id: 'schedule-organization-context',
                name: 'Organization review',
              ),
              targetExisted: false,
            ),
            employees: employees,
            shiftTemplates: const [
              ShiftTemplate(
                id: 'context-gen',
                code: 'GEN',
                name: 'GEN',
                shortName: 'GEN',
                startTime: Duration(hours: 8),
                endTime: Duration(hours: 16),
                color: 0xff123456,
                workingHours: 8,
              ),
            ],
            employeeScopeSnapshot: snapshot,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.text('แยก Context ของ Section นี้');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      final contextId =
          GridRosterSectionContext.idFor(report.sections.single);
      final departmentDropdown = find.byKey(
        ValueKey('context-department-$contextId'),
      );
      await tester.ensureVisible(departmentDropdown);
      await tester.tap(departmentDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('D2 — Department Two').last);
      await tester.pumpAndSettle();

      expect(find.text('Alpha One'), findsNothing);
      expect(find.text('Beta Two'), findsOneWidget);
      final permittedEmployee = find.byKey(
        ValueKey('context-employee-$contextId-employee-two'),
      );
      expect(permittedEmployee, findsOneWidget);
      await tester.tap(permittedEmployee);
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(permittedEmployee).value,
        isTrue,
      );
      expect(
        find.text('รหัสแผนกองค์กร: organization-department-two'),
        findsOneWidget,
      );
      expect(find.text('รหัสแผนกส่วนตัว: same-local-id'), findsNothing);
    },
  );

  testWidgets('failed region split preserves the existing review decisions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final assignment = MonthlyRosterAssignment(
      sectionTitle: 'Existing source section',
      rowLabel: 'GEN',
      rowIndex: 2,
      workerName: 'Somchai',
      date: DateTime(2026, 11, 1),
      sourceCell: 'B3',
      spreadsheetId: 'book-1',
      sheetId: 7,
      sheetTitle: 'Sheet A',
      columnIndex: 1,
    );
    final invalidCells = [
      NormalizedCell(
        sheetId: 7,
        sheetTitle: 'Sheet A',
        a1: 'A1',
        rowIndex: 0,
        columnIndex: 0,
        text: 'not a roster',
        rawValue: 'not a roster',
      ),
    ];
    final candidates = [
      RosterRegionCandidate(
        id: 'invalid-region-a',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 0,
        startColumn: 0,
        endColumn: 0,
        sourceCells: invalidCells,
        evidence: const ['populated_source_cells'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
      RosterRegionCandidate(
        id: 'invalid-region-b',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 0,
        startColumn: 6,
        endColumn: 6,
        sourceCells: [
          NormalizedCell(
            sheetId: 7,
            sheetTitle: 'Sheet A',
            a1: 'G1',
            rowIndex: 0,
            columnIndex: 6,
            text: 'also not a roster',
            rawValue: 'also not a roster',
          ),
        ],
        evidence: const ['populated_source_cells'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'Existing source section',
          headerRowIndex: 1,
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 1),
          rowLabels: const ['GEN'],
          dateColumns: [
            MonthlyRosterDateColumn(
              columnIndex: 1,
              displayedDay: 1,
              date: DateTime(2026, 11, 1),
            ),
          ],
          rosterRows: const [
            MonthlyRosterRow(rowIndex: 2, label: 'GEN'),
          ],
          sourceSpreadsheetId: 'book-1',
          sourceSheetId: 7,
          sourceSheetTitle: 'Sheet A',
          assignments: [assignment],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:failed-region-split',
      regionCandidates: candidates,
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:failed-region-split',
      targetScheduleId: 'schedule-failed-region-split',
      targetScheduleRevision: 'absent:schedule-failed-region-split',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-failed-region-split',
              name: 'Failed region split review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final include = find.text('นำรายการนี้เข้า Schedule');
    await tester.ensureVisible(include);
    await tester.tap(include);
    await tester.pumpAndSettle();

    final regionHeading = find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await tester.ensureVisible(regionHeading);
    await tester.tap(regionHeading);
    await tester.pumpAndSettle();

    // Candidate tiles are lazy children of the expanded review list. Scroll
    // the actual list until each tile is mounted before interacting with it.
    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );
    for (final candidate in candidates) {
      // The tile title includes the sheet label before the candidate ID;
      // use a substring finder instead of widgetWithText's exact text match.
      final candidateTile = find.ancestor(
        of: find.textContaining(candidate.id),
        matching: find.byType(CheckboxListTile),
      );
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: candidateTile,
        dragOffset: const Offset(0, -160),
      );
      await tester.tap(candidateTile);
      await tester.pumpAndSettle();
    }
    final mergeAction = find.text('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (2)');
    await tester.ensureVisible(mergeAction);
    expect(mergeAction, findsOneWidget);
    await tester.tap(mergeAction);
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันรวมพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    // Cancel keeps the candidate selection intact and leaves the original
    // review decisions untouched.
    expect(
      find.text('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (2)'),
      findsOneWidget,
    );

    final splitAction = find.text('ยืนยันแยกทุกพื้นที่เป็น Section');
    await tester.ensureVisible(splitAction);
    await tester.tap(splitAction);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยืนยันแยกพื้นที่'));
    await tester.pumpAndSettle();

    expect(find.textContaining('แยกพื้นที่ไม่สำเร็จ'), findsOneWidget);
    final includeTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'นำรายการนี้เข้า Schedule'),
    );
    expect(includeTile.value, isTrue);
  });

  testWidgets('reviewer must confirm before splitting source regions into independent Sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    List<NormalizedCell> cellsFor({
      required int firstColumn,
      required String title,
      required String shiftLabel,
    }) {
      NormalizedCell cell(int row, int column, Object value) {
        final absoluteColumn = firstColumn + column;
        return NormalizedCell(
          sheetId: 7,
          sheetTitle: 'Sheet A',
          a1: '${String.fromCharCode(65 + absoluteColumn)}${row + 1}',
          rowIndex: row,
          columnIndex: absoluteColumn,
          text: value.toString(),
          rawValue: value,
        );
      }

      return [
        cell(0, 0, title),
        cell(1, 0, 'เวร'),
        cell(1, 1, 'จ'),
        cell(1, 2, 'อ'),
        cell(1, 3, 'พ'),
        cell(2, 0, 'วันที่'),
        cell(2, 1, '1'),
        cell(2, 2, '2'),
        cell(2, 3, '3'),
        cell(3, 0, shiftLabel),
        cell(3, 1, 'นาย ก'),
        cell(3, 2, 'นาย ข'),
        cell(3, 3, 'นาย ค'),
      ];
    }

    final firstCells = cellsFor(
      firstColumn: 0,
      title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'GEN',
    );
    final secondCells = cellsFor(
      firstColumn: 6,
      title: 'คลินิก A ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'คลินิก A',
    );
    final candidates = [
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c0-3',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 0,
        endColumn: 3,
        sourceCells: firstCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c6-9',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 6,
        endColumn: 9,
        sourceCells: secondCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
          headerRowIndex: 2,
          sourceSpreadsheetId: 'book-1',
          sourceSheetId: 7,
          sourceSheetTitle: 'Sheet A',
          sourceCells: [...firstCells, ...secondCells],
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
              rowLabel: 'GEN',
              rowIndex: 3,
              workerName: 'นาย ก',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B4',
              spreadsheetId: 'book-1',
              sheetId: 7,
              sheetTitle: 'Sheet A',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:region-split-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'split-roster.png',
        originalFingerprint: 'sha256:split-original',
        croppedFingerprint: 'sha256:region-split-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'split-observation',
          text: 'นาย ก',
          bounds: RosterSourceBounds(left: .10, top: .30, right: .25, bottom: .36),
        ),
      ],
      regionCandidates: candidates,
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:region-split-ui',
      targetScheduleId: 'schedule-region-split',
      targetScheduleRevision: 'absent:schedule-region-split',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-region-split',
              name: 'Region split review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );

    final includeAssignment = find.text('นำรายการนี้เข้า Schedule');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: includeAssignment,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment);
    await tester.pumpAndSettle();

    final sectionLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: sectionLayoutHeading,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final boundsCanvas = find.byKey(
      const ValueKey('roster-image-cell-bounds-canvas'),
    );
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: boundsCanvas,
      dragOffset: const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    // Drawing and normalized-coordinate behavior is covered by the dedicated
    // RosterImageCellBoundsEditor widget tests. This page test verifies that
    // the editor is attached to the selected source assignment.
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );
    final regionHeading = find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: regionHeading,
      // The region card precedes the assignment editor in the lazy list.
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(regionHeading);
    await tester.pumpAndSettle();

    final splitAction = find.text('ยืนยันแยกทุกพื้นที่เป็น Section');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: splitAction,
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(splitAction);
    await tester.pumpAndSettle();

    expect(find.text('ยืนยันแยกพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันแยกทุกพื้นที่เป็น Section'), findsOneWidget);
    expect(
      find.text('แยกเป็น Section อิสระแล้ว — กรุณาตรวจ Context ของแต่ละส่วน'),
      findsNothing,
    );

    await tester.tap(find.text('ยืนยันแยกทุกพื้นที่เป็น Section'));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันแยกพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยืนยันแยกพื้นที่'));
    await tester.pumpAndSettle();

    final segmentedStatus = find.text(
      'แยกเป็น Section อิสระแล้ว — กรุณาตรวจ Context ของแต่ละส่วน',
    );
    // Rebuilds may evict an expanded ListView child; re-open its stable
    // ExpansionTile before asserting the persistent split state.
    if (segmentedStatus.evaluate().isEmpty) {
      // The source-region card itself is a lazy list child. Mount it before
      // deciding whether its ExpansionTile needs to be reopened.
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: regionHeading,
        dragOffset: const Offset(0, 180),
      );
      if (segmentedStatus.evaluate().isEmpty) {
        await tester.tap(regionHeading);
        await tester.pumpAndSettle();
      }
    }
    expect(segmentedStatus, findsOneWidget);
    expect(
      find.textContaining('แยกพื้นที่เป็น 2 Section แล้ว'),
      findsOneWidget,
    );
    expect(find.textContaining('เวร ✓'), findsNothing);
    final replacementLayout = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: replacementLayout,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );
  });

  testWidgets('reviewer can merge selected source regions while retaining provenance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    List<NormalizedCell> cellsFor({
      required int firstColumn,
      required String title,
      required String shiftLabel,
    }) {
      NormalizedCell cell(int row, int column, Object value) {
        final absoluteColumn = firstColumn + column;
        return NormalizedCell(
          sheetId: 7,
          sheetTitle: 'Sheet A',
          a1: '${String.fromCharCode(65 + absoluteColumn)}${row + 1}',
          rowIndex: row,
          columnIndex: absoluteColumn,
          text: value.toString(),
          rawValue: value,
        );
      }

      return [
        cell(0, 0, title),
        cell(1, 0, 'เวร'),
        cell(1, 1, 'จ'),
        cell(1, 2, 'อ'),
        cell(1, 3, 'พ'),
        cell(2, 0, 'วันที่'),
        cell(2, 1, '1'),
        cell(2, 2, '2'),
        cell(2, 3, '3'),
        cell(3, 0, shiftLabel),
        cell(3, 1, 'นาย ก'),
        cell(3, 2, 'นาย ข'),
        cell(3, 3, 'นาย ค'),
      ];
    }

    final firstCells = cellsFor(
      firstColumn: 0,
      title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'GEN',
    );
    final secondCells = cellsFor(
      firstColumn: 6,
      title: 'คลินิก A ประจำเดือน พฤศจิกายน พ.ศ. 2569',
      shiftLabel: 'คลินิก A',
    );
    final candidates = [
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c0-3',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 0,
        endColumn: 3,
        sourceCells: firstCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
      RosterRegionCandidate(
        id: 'sheet-7:r0-3:c6-9',
        spreadsheetId: 'book-1',
        spreadsheetTitle: 'Roster',
        sheetId: 7,
        sheetTitle: 'Sheet A',
        startRow: 0,
        endRow: 3,
        startColumn: 6,
        endColumn: 9,
        sourceCells: secondCells,
        evidence: const ['date_header_like_evidence'],
        sourceLocationKind: RosterSourceLocationKind.originalGridCell,
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
          headerRowIndex: 2,
          sourceSpreadsheetId: 'book-1',
          sourceSheetId: 7,
          sourceSheetTitle: 'Sheet A',
          sourceCells: [...firstCells, ...secondCells],
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN ประจำเดือน พฤศจิกายน พ.ศ. 2569',
              rowLabel: 'GEN',
              rowIndex: 3,
              workerName: 'นาย ก',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B4',
              spreadsheetId: 'book-1',
              sheetId: 7,
              sheetTitle: 'Sheet A',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:region-split-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'split-roster.png',
        originalFingerprint: 'sha256:split-original',
        croppedFingerprint: 'sha256:region-split-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'split-observation',
          text: 'นาย ก',
          bounds: RosterSourceBounds(left: .10, top: .30, right: .25, bottom: .36),
        ),
      ],
      regionCandidates: candidates,
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:region-split-ui',
      targetScheduleId: 'schedule-region-split',
      targetScheduleRevision: 'absent:schedule-region-split',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-region-split',
              name: 'Region split review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );

    final includeAssignment = find.text('นำรายการนี้เข้า Schedule');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: includeAssignment,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment);
    await tester.pumpAndSettle();

    final sectionLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: sectionLayoutHeading,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final boundsCanvas = find.byKey(
      const ValueKey('roster-image-cell-bounds-canvas'),
    );
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: boundsCanvas,
      dragOffset: const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    // Drawing and normalized-coordinate behavior is covered by the dedicated
    // RosterImageCellBoundsEditor widget tests. This page test verifies that
    // the editor is attached to the selected source assignment.
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );

    final regionHeading = find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: regionHeading,
      // The region card precedes the assignment editor in the lazy list.
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(regionHeading);
    await tester.pumpAndSettle();

    // Select the two source regions explicitly before merging them. The
    // candidate checkboxes are lazy children, so scroll until each is mounted.
    for (final candidate in candidates) {
      // The tile title includes the sheet label before the candidate ID;
      // use a substring finder instead of widgetWithText's exact text match.
      final candidateTile = find.ancestor(
        of: find.textContaining(candidate.id),
        matching: find.byType(CheckboxListTile),
      );
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: candidateTile,
        dragOffset: const Offset(0, -160),
      );
      await tester.tap(candidateTile);
      await tester.pumpAndSettle();
    }

    final mergeAction = find.text('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียว (2)');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: mergeAction,
      dragOffset: const Offset(0, 180),
    );
    await tester.tap(mergeAction);
    await tester.pumpAndSettle();

    expect(find.text('ยืนยันรวมพื้นที่ตาราง'), findsOneWidget);
    await tester.tap(find.text('ยืนยันรวมพื้นที่'));
    await tester.pumpAndSettle();

    final groupedStatus = find.text(
      'รวมพื้นที่ที่เลือกเป็นกลุ่มแล้ว — กรุณาตรวจ Context และพิกัดต้นฉบับ',
    );
    if (groupedStatus.evaluate().isEmpty) {
      // A setState after grouping may evict/collapse the lazy region card.
      // Bring the card into the list before reopening it for the durable-state
      // assertion; the grouping confirmation itself remains mandatory above.
      await _dragListUntilTextExists(
        tester,
        list: reviewList,
        target: regionHeading,
        dragOffset: const Offset(0, 180),
      );
      if (groupedStatus.evaluate().isEmpty) {
        await tester.tap(regionHeading);
        await tester.pumpAndSettle();
      }
    }
    expect(groupedStatus, findsOneWidget);
    expect(
      find.textContaining('รวมพื้นที่ที่เลือกเป็นกลุ่มเดียวแล้ว'),
      findsOneWidget,
    );
    expect(find.textContaining('เวร ✓'), findsNothing);
    final replacementLayout = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: replacementLayout,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );
  });

  testWidgets('reviewer can configure a separate Context for each Section', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'Context section',
          headerRowIndex: 1,
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'Context section',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Somchai',
              date: DateTime(2026, 12, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceFingerprint: 'sha256:context-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [
        ShiftTemplate(
          id: 'context-gen',
          code: 'GEN',
          name: 'GEN',
          shortName: 'GEN',
          startTime: Duration(hours: 8),
          endTime: Duration(hours: 16),
          color: 0xff123456,
          workingHours: 8,
        ),
        ShiftTemplate(
          id: 'context-unrelated',
          code: 'XOPD',
          name: 'X-OPD',
          shortName: 'XOPD',
          startTime: Duration(hours: 9),
          endTime: Duration(hours: 17),
          color: 0xff654321,
          workingHours: 8,
        ),
      ],
      sourceFingerprint: 'sha256:context-ui',
      targetScheduleId: 'schedule-context-ui',
      targetScheduleRevision: 'absent:schedule-context-ui',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-context-ui',
              name: 'Context review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [
            ShiftTemplate(
              id: 'context-gen',
              code: 'GEN',
              name: 'GEN',
              shortName: 'GEN',
              startTime: Duration(hours: 8),
              endTime: Duration(hours: 16),
              color: 0xff123456,
              workingHours: 8,
            ),
            ShiftTemplate(
              id: 'context-unrelated',
              code: 'XOPD',
              name: 'X-OPD',
              shortName: 'XOPD',
              startTime: Duration(hours: 9),
              endTime: Duration(hours: 17),
              color: 0xff654321,
              workingHours: 8,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggle = find.text('แยก Context ของ Section นี้');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('ระบบปฏิทินของ Section'), findsOneWidget);
    expect(find.text('เขตเวลา'), findsOneWidget);
    expect(find.text('บุคลากรที่อนุญาตใน Section นี้'), findsOneWidget);
    expect(find.text('Template เวลาแบบตรงชื่อเวรต้นฉบับ (ไม่บังคับ)'), findsOneWidget);
    expect(find.text('GEN — GEN'), findsOneWidget);
    expect(find.text('XOPD — X-OPD'), findsNothing);
  });

  testWidgets('reviewer can explicitly confirm OCR header axes', (
    tester,
  ) async {
    final observations = [
      RosterSourceObservation(
        id: 'ocr-ui-1',
        text: '01/12/2569',
        bounds: RosterSourceBounds(left: 0.10, top: 0.10, right: 0.30, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'ocr-ui-2',
        text: '02/12/2569',
        bounds: RosterSourceBounds(left: 0.60, top: 0.10, right: 0.80, bottom: 0.16),
      ),
      RosterSourceObservation(
        id: 'ocr-ui-3',
        text: 'Somchai',
        bounds: RosterSourceBounds(left: 0.10, top: 0.35, right: 0.30, bottom: 0.41),
      ),
      RosterSourceObservation(
        id: 'ocr-ui-4',
        text: 'D',
        bounds: RosterSourceBounds(left: 0.60, top: 0.35, right: 0.65, bottom: 0.41),
      ),
    ];
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'OCR section',
          headerRowIndex: 1,
          startDate: DateTime(2026, 12, 1),
          endDate: DateTime(2026, 12, 2),
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'OCR section',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Somchai',
              date: DateTime(2026, 12, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceObservations: observations,
      regionCandidates: const [
        RosterRegionCandidate(
          id: 'sheet-0:r0-2:c0-3',
          sheetId: 0,
          sheetTitle: 'OCR section',
          startRow: 0,
          endRow: 2,
          startColumn: 0,
          endColumn: 3,
          sourceCells: [],
          evidence: ['date_header_like_evidence'],
          blankColumnGaps: [2],
        ),
      ],
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:ocr-layout-ui',
      targetScheduleId: 'schedule-ocr-ui',
      targetScheduleRevision: 'absent:schedule-ocr-ui',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-ocr-ui',
              name: 'OCR review',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sourceRegionHeading =
        find.text('ขอบเขตตารางจากต้นฉบับ (ยังไม่ยืนยัน)');
    await tester.ensureVisible(sourceRegionHeading);
    expect(sourceRegionHeading, findsOneWidget);

    final sectionLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await tester.scrollUntilVisible(
      sectionLayoutHeading,
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final observationSelector = find.text('เลือก Observation ที่อยู่ในขอบเขตนี้');
    await tester.ensureVisible(observationSelector);
    await tester.pumpAndSettle();
    await tester.tap(observationSelector);
    await tester.pumpAndSettle();

    for (final observationText in ['01/12/2569', '02/12/2569', 'Somchai', 'D']) {
      final observation = find.widgetWithText(CheckboxListTile, observationText);
      await tester.ensureVisible(observation);
      await tester.pumpAndSettle();
      await tester.tap(observation);
      await tester.pumpAndSettle();
    }

    final confirm = find.text('ยืนยัน Layout ของ Section นี้');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(confirm, findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    final orientationLabel = find.text('แนววันที่');
    await tester.ensureVisible(orientationLabel);
    await tester.pumpAndSettle();
    expect(orientationLabel, findsOneWidget);
    expect(find.text('วันที่ตามคอลัมน์'), findsOneWidget);
    expect(find.text('เลือกหัววันที่หลายระดับ'), findsOneWidget);
    expect(find.text('เลือกหัวบุคลากรหลายระดับ'), findsOneWidget);
  });

  testWidgets(
    'changing a Section OCR layout clears assignment evidence mapped under the old axes',
    (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final observations = [
        RosterSourceObservation(
          id: 'stale-date',
          text: '01/12/2569',
          bounds: RosterSourceBounds(left: .10, top: .10, right: .30, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'stale-date-2',
          text: '02/12/2569',
          bounds: RosterSourceBounds(left: .60, top: .10, right: .80, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'stale-person',
          text: 'Somchai',
          bounds: RosterSourceBounds(left: .10, top: .35, right: .30, bottom: .41),
        ),
        RosterSourceObservation(
          id: 'stale-shift',
          text: 'D',
          bounds: RosterSourceBounds(left: .60, top: .35, right: .80, bottom: .41),
        ),
      ];
      final section = MonthlyRosterSection(
        title: 'OCR mapping invalidation',
        headerRowIndex: 1,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 2),
        assignments: [
          MonthlyRosterAssignment(
            sectionTitle: 'OCR mapping invalidation',
            rowLabel: 'GEN',
            rowIndex: 2,
            workerName: 'Somchai',
            date: DateTime(2026, 12, 1),
            sourceCell: 'B3',
          ),
        ],
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: MonthlyRosterParseReport(
          sections: [section],
          warnings: const [],
          sourceObservations: observations,
        ),
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: 'sha256:ocr-mapping-invalidation',
        targetScheduleId: 'schedule-ocr-mapping-invalidation',
        targetScheduleRevision: 'absent:schedule-ocr-mapping-invalidation',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(
                id: 'schedule-ocr-mapping-invalidation',
                name: 'OCR mapping invalidation',
              ),
              targetExisted: false,
            ),
            employees: const [],
            shiftTemplates: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sectionId = GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        section,
      );
      final layoutSelector = find.text('เลือก Observation ที่อยู่ในขอบเขตนี้');
      await tester.ensureVisible(layoutSelector);
      await tester.tap(layoutSelector);
      await tester.pumpAndSettle();
      for (final value in ['01/12/2569', '02/12/2569', 'Somchai', 'D']) {
        final item = find.widgetWithText(CheckboxListTile, value).first;
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      final confirm = find.text('ยืนยัน Layout ของ Section นี้');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      final include = find.text('นำรายการนี้เข้า Schedule');
      await tester.ensureVisible(include);
      await tester.tap(include);
      await tester.pumpAndSettle();

      final dateEvidence = find.text('หลักฐานวันที่ (0 ชิ้น)');
      await tester.ensureVisible(dateEvidence);
      await tester.tap(dateEvidence);
      await tester.pumpAndSettle();
      final mappedDate = find.widgetWithText(CheckboxListTile, '01/12/2569').last;
      await tester.ensureVisible(mappedDate);
      await tester.tap(mappedDate);
      await tester.pumpAndSettle();
      expect(find.text('หลักฐานวันที่ (1 ชิ้น)'), findsOneWidget);

      final orientation = find.byKey(
        ValueKey('ocr-layout-orientation-$sectionId'),
      );
      await tester.ensureVisible(orientation);
      await tester.tap(orientation);
      await tester.pumpAndSettle();
      await tester.tap(find.text('วันที่ตามแถว').last);
      await tester.pumpAndSettle();

      expect(find.text('หลักฐานวันที่ (0 ชิ้น)'), findsOneWidget);
    },
  );

  testWidgets(
    'OCR observations and orientation remain isolated between Sections',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final observations = [
        RosterSourceObservation(id: 'a-date-1', text: 'A date 1', bounds: RosterSourceBounds(left: .10, top: .10, right: .30, bottom: .16)),
        RosterSourceObservation(id: 'a-date-2', text: 'A date 2', bounds: RosterSourceBounds(left: .60, top: .10, right: .80, bottom: .16)),
        RosterSourceObservation(id: 'a-person', text: 'A person', bounds: RosterSourceBounds(left: .10, top: .35, right: .30, bottom: .41)),
        RosterSourceObservation(id: 'a-shift', text: 'A shift', bounds: RosterSourceBounds(left: .60, top: .35, right: .80, bottom: .41)),
        RosterSourceObservation(id: 'b-date-1', text: 'B date 1', bounds: RosterSourceBounds(left: .10, top: .55, right: .16, bottom: .70)),
        RosterSourceObservation(id: 'b-date-2', text: 'B date 2', bounds: RosterSourceBounds(left: .35, top: .55, right: .41, bottom: .70)),
        RosterSourceObservation(id: 'b-person', text: 'B person', bounds: RosterSourceBounds(left: .10, top: .80, right: .16, bottom: .95)),
        RosterSourceObservation(id: 'b-shift', text: 'B shift', bounds: RosterSourceBounds(left: .35, top: .80, right: .41, bottom: .95)),
      ];
      MonthlyRosterSection section(String title, String cell, int row) =>
          MonthlyRosterSection(
            title: title,
            headerRowIndex: row - 1,
            startDate: DateTime(2026, 12, 1),
            endDate: DateTime(2026, 12, 2),
            assignments: [
              MonthlyRosterAssignment(
                sectionTitle: title,
                rowLabel: title,
                rowIndex: row,
                workerName: title,
                date: DateTime(2026, 12, 1),
                sourceCell: cell,
              ),
            ],
          );
      final report = MonthlyRosterParseReport(
        sections: [section('Alpha context', 'B3', 2), section('Beta context', 'G8', 7)],
        warnings: const [],
        sourceObservations: observations,
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: report,
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: 'sha256:section-isolation',
        targetScheduleId: 'schedule-section-isolation',
        targetScheduleRevision: 'absent:schedule-section-isolation',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(id: 'schedule-section-isolation', name: 'Section isolation'),
              targetExisted: false,
            ),
            employees: const [],
            shiftTemplates: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selectors = find.text('เลือก Observation ที่อยู่ในขอบเขตนี้');
      await tester.scrollUntilVisible(selectors.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(selectors.at(0));
      await tester.pumpAndSettle();
      for (final value in ['A date 1', 'A date 2', 'A person', 'A shift']) {
        final item = find.widgetWithText(CheckboxListTile, value);
        await tester.scrollUntilVisible(item, 180, scrollable: find.byType(Scrollable).first);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await tester.scrollUntilVisible(selectors.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(selectors.at(1));
      await tester.pumpAndSettle();
      final crossSectionObservation = find.widgetWithText(CheckboxListTile, 'A date 1').last;
      await tester.scrollUntilVisible(crossSectionObservation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<CheckboxListTile>(crossSectionObservation).onChanged, isNull);

      for (final value in ['B date 1', 'B date 2', 'B person', 'B shift']) {
        final item = find.widgetWithText(CheckboxListTile, value).last;
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      final confirmations = find.text('ยืนยัน Layout ของ Section นี้');
      await tester.scrollUntilVisible(confirmations.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(confirmations.at(0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(confirmations.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(confirmations.at(1));
      await tester.pumpAndSettle();

      final alphaId = GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        session.sections[0].assessment.section,
      );
      final betaId = GridRosterCanonicalConverter.sectionIdFor(
        session.sourceFingerprint,
        session.sections[1].assessment.section,
      );
      final alphaOrientation = find.byKey(ValueKey('ocr-layout-orientation-$alphaId'));
      final betaOrientation = find.byKey(ValueKey('ocr-layout-orientation-$betaId'));
      await tester.scrollUntilVisible(alphaOrientation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<DropdownButtonFormField<GridRosterOcrLayoutOrientation>>(alphaOrientation).initialValue,
          GridRosterOcrLayoutOrientation.datesAcrossColumns);
      await tester.scrollUntilVisible(betaOrientation, 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(betaOrientation);
      await tester.pumpAndSettle();
      await tester.tap(find.text('วันที่ตามแถว').last);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(alphaOrientation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<DropdownButtonFormField<GridRosterOcrLayoutOrientation>>(alphaOrientation).initialValue,
          GridRosterOcrLayoutOrientation.datesAcrossColumns);
      await tester.scrollUntilVisible(betaOrientation, 180, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<DropdownButtonFormField<GridRosterOcrLayoutOrientation>>(betaOrientation).initialValue,
          GridRosterOcrLayoutOrientation.datesDownRows);

      // Header axes are independently selected and persisted per Section.
      final dateGroups = find.text('เลือกหัววันที่หลายระดับ');
      await tester.scrollUntilVisible(dateGroups.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(dateGroups.at(0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(dateGroups.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(dateGroups.at(1));
      await tester.pumpAndSettle();

      final employeeGroups = find.text('เลือกหัวบุคลากรหลายระดับ');
      await tester.scrollUntilVisible(employeeGroups.at(0), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(employeeGroups.at(0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(employeeGroups.at(1), 180, scrollable: find.byType(Scrollable).first);
      await tester.tap(employeeGroups.at(1));
      await tester.pumpAndSettle();

      final alphaDateHeader0 = find.byKey(ValueKey('ocr-date-header-$alphaId-0'));
      final alphaDateHeader1 = find.byKey(ValueKey('ocr-date-header-$alphaId-1'));
      final alphaEmployeeHeader = find.byKey(ValueKey('ocr-employee-header-$alphaId-0'));
      final betaDateHeader = find.byKey(ValueKey('ocr-date-header-$betaId-0'));
      final betaEmployeeHeader = find.byKey(ValueKey('ocr-employee-header-$betaId-0'));
      for (final header in [
        alphaDateHeader0,
        alphaDateHeader1,
        alphaEmployeeHeader,
        betaDateHeader,
        betaEmployeeHeader,
      ]) {
        await tester.scrollUntilVisible(header, 180, scrollable: find.byType(Scrollable).first);
        await tester.tap(header);
        await tester.pumpAndSettle();
      }

      expect(tester.widget<CheckboxListTile>(alphaDateHeader0).value, isTrue);
      expect(tester.widget<CheckboxListTile>(alphaDateHeader1).value, isTrue);
      expect(tester.widget<CheckboxListTile>(alphaEmployeeHeader).value, isTrue);
      expect(tester.widget<CheckboxListTile>(betaDateHeader).value, isTrue);
      expect(tester.widget<CheckboxListTile>(betaEmployeeHeader).value, isTrue);
    },
  );

  testWidgets('all Grid assignments start excluded until reviewer opts in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN November 2026',
          headerRowIndex: 1,
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN November 2026',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Somchai Example',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const ['Broken worksheet could not be read.'],
      sourceSheetCount: 2,
      sourceFingerprint: 'sha256:source-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'roster.png',
        originalFingerprint: 'sha256:original-ui',
        croppedFingerprint: 'sha256:source-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'ocr-1',
          text: 'Employee',
          bounds: RosterSourceBounds(left: 0.05, top: 0.10, right: 0.20, bottom: 0.16),
        ),
        RosterSourceObservation(
          id: 'ocr-2',
          text: '01/11/2569',
          bounds: RosterSourceBounds(left: 0.45, top: 0.10, right: 0.60, bottom: 0.16),
        ),
        RosterSourceObservation(
          id: 'ocr-3',
          text: 'Somchai',
          bounds: RosterSourceBounds(left: 0.052, top: 0.30, right: 0.19, bottom: 0.36),
        ),
        RosterSourceObservation(
          id: 'ocr-4',
          text: 'N',
          bounds: RosterSourceBounds(left: 0.452, top: 0.30, right: 0.50, bottom: 0.36),
        ),
      ],
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: [_employee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-1',
              name: 'November roster',
            ),
            targetExisted: false,
          ),
          employees: const [_employee],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The reviewer field is in the first lazy ListView item. Assert it
    // while that item is still built, before scrolling to later assignments.
    expect(find.text('รหัสหรือชื่อผู้ตรวจสอบ'), findsOneWidget);

    // Warning cards and assignment rows are separate lazy ListView children.
    // Bring each source-backed item into the viewport before asserting it;
    // off-screen children may be disposed by the sliver.
    final warning = find.text('Broken worksheet could not be read.');
    await tester.ensureVisible(warning);
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(
      find.textContaining('พิกัดกลับสู่ภาพต้นฉบับ: ยังไม่ทราบ'),
      findsOneWidget,
    );

    // The OCR provenance and image-lineage cards add content before the
    // assignment list. Bring the assignment checkbox into the viewport
    // before querying its widget.
    final assignmentTitle = find.text('นำรายการนี้เข้า Schedule');
    await tester.scrollUntilVisible(
      assignmentTitle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final checkboxFinder = find.byWidgetPredicate(
      (widget) =>
          widget is CheckboxListTile &&
          widget.title is Text &&
          (widget.title as Text).data == 'นำรายการนี้เข้า Schedule',
    );
    final checkbox = tester.widget<CheckboxListTile>(checkboxFinder);
    expect(checkbox.value, isFalse);
    expect(find.text('นำรายการนี้เข้า Schedule'), findsOneWidget);
    expect(find.text('OCR Layout / Region ของ Section นี้'), findsOneWidget);
    expect(find.text('เลือก Observation ที่อยู่ในขอบเขตนี้'), findsOneWidget);
    final cellRoleLabel = find.text('บทบาทของเซลล์ที่กำลังกำหนดกรอบ');
    await tester.ensureVisible(cellRoleLabel);
    await tester.pumpAndSettle();
    expect(cellRoleLabel, findsOneWidget);
    expect(find.byKey(const ValueKey('roster-image-cell-bounds-canvas')), findsOneWidget);
    final imageEvidenceHeading = find.text('หลักฐานแหล่งที่มาของภาพ');
    await tester.scrollUntilVisible(imageEvidenceHeading, 180, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    // A reverse scroll can leave the title at the very top edge, behind
    // the fixed AppBar. Move it into the unobstructed viewport before tap.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 96));
    await tester.pumpAndSettle();
    await tester.tap(imageEvidenceHeading);
    await tester.pumpAndSettle();
    expect(find.text('Original image fingerprint'), findsOneWidget);
    expect(find.text('Cropped image fingerprint'), findsOneWidget);

    final includeAssignment = find.byWidgetPredicate(
      (widget) =>
          widget is CheckboxListTile &&
          widget.title is Text &&
          (widget.title as Text).data == 'นำรายการนี้เข้า Schedule',
    );
    await tester.ensureVisible(includeAssignment);
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('ยังไม่มีเวลาที่ยืนยันได้สำหรับชื่อเวรต้นฉบับนี้: GEN'),
      findsOneWidget,
    );
    expect(
      find.text('Template เวลา (ไม่บังคับ)'),
      findsOneWidget,
    );
    expect(find.text('เวลาเริ่ม (HH:mm)'), findsOneWidget);
    expect(find.text('เวลาสิ้นสุด (HH:mm)'), findsOneWidget);
    expect(
      find.textContaining('ชื่อเวรใน Schedule จะคงตามต้นฉบับ'),
      findsOneWidget,
    );
  });

  testWidgets('alias suggestions never preselect an employee', (tester) async {
    final aliasEmployee = _employee.copyWith(
      alternateNames: 'Former Name',
    );
    final report = MonthlyRosterParseReport(
      sections: [
        MonthlyRosterSection(
          title: 'GEN November 2026',
          headerRowIndex: 1,
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 30),
          assignments: [
            MonthlyRosterAssignment(
              sectionTitle: 'GEN November 2026',
              rowLabel: 'GEN',
              rowIndex: 2,
              workerName: 'Former Name',
              date: DateTime(2026, 11, 1),
              sourceCell: 'B3',
            ),
          ],
        ),
      ],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:source-alias-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: [aliasEmployee],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-alias-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-1',
              name: 'November roster',
            ),
            targetExisted: false,
          ),
          employees: [aliasEmployee],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ชื่อจากต้นฉบับ: Former Name'), findsOneWidget);
    expect(
      find.text('คำแนะนำพนักงาน: ${aliasEmployee.displayName}'),
      findsOneWidget,
    );
    final checkboxFinder = find.byWidgetPredicate(
      (widget) =>
          widget is CheckboxListTile &&
          widget.title is Text &&
          (widget.title as Text).data == 'นำรายการนี้เข้า Schedule',
    );
    // The fixed commit bar occupies the bottom of the test viewport. Bring
    // the assignment control fully into the ListView's visible area before
    // tapping; otherwise the tap can land on the commit bar underneath it.
    await tester.ensureVisible(checkboxFinder);
    await tester.pumpAndSettle();

    final checkbox = tester.widget<CheckboxListTile>(checkboxFinder);
    expect(checkbox.value, isFalse);
    expect(checkbox.onChanged, isNotNull);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    await tester.tap(checkboxFinder);
    await tester.pumpAndSettle();

    // Each opted-in assignment has two independent controls: employee
    // resolution and shift-template resolution. Scope this assertion to the
    // employee field instead of assuming the card contains only one dropdown.
    final employeeDropdownFinder = find.byWidgetPredicate(
      (widget) =>
          widget is DropdownButtonFormField<String> &&
          widget.decoration.labelText == 'ยืนยันพนักงาน',
    );
    expect(employeeDropdownFinder, findsOneWidget);
    var dropdown = tester.widget<DropdownButtonFormField<String>>(
      employeeDropdownFinder,
    );
    expect(dropdown.initialValue, isNull);

    await tester.tap(employeeDropdownFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.text(aliasEmployee.displayName).last);
    await tester.pumpAndSettle();

    dropdown = tester.widget<DropdownButtonFormField<String>>(
      employeeDropdownFinder,
    );
    expect(dropdown.initialValue, aliasEmployee.id);
  });

  testWidgets('reviewer can reparse a section with an explicit date orientation', (
    tester,
  ) async {
    List<NormalizedCell> row(int rowIndex, List<Object?> values) => [
      for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
        if (values[columnIndex] != null)
          NormalizedCell(
            sheetId: 1,
            sheetTitle: 'X-OPD',
            a1: '',
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: values[columnIndex] is String
                ? values[columnIndex] as String
                : null,
            rawValue: values[columnIndex],
          ),
    ];
    final sourceCells = [
      ...row(0, [null, 'เวรเช้า', 'เวรบ่าย']),
      ...row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
      for (var day = 1; day <= 7; day++)
        ...row(day + 1, [day, 'Somchai Example', 'Somsri Example']),
    ];
    final section = MonthlyRosterSection(
      title: 'Ambiguous roster layout',
      headerRowIndex: 0,
      orientation: RosterGridOrientation.datesAcrossColumns,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 7),
      sourceSpreadsheetId: 'spreadsheet-1',
      sourceSheetId: 1,
      sourceSheetTitle: 'X-OPD',
      sourceCells: sourceCells,
      assignments: const [],
    );
    final report = MonthlyRosterParseReport(
      sections: [section],
      warnings: const [],
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:orientation-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:orientation-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-1',
              name: 'November roster',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final orientationField =
        find.byType(DropdownButtonFormField<RosterGridOrientation>);
    expect(orientationField, findsOneWidget);
    await tester.ensureVisible(orientationField);
    await tester.pumpAndSettle();
    await tester.tap(orientationField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('วันที่เรียงตามแถว').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('เปลี่ยนแนววันที่และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('ชื่อจากต้นฉบับ: Somchai Example'), findsNWidgets(7));
    expect(find.text('ชื่อจากต้นฉบับ: Somsri Example'), findsNWidgets(7));
  });


  testWidgets('date anomaly choices are isolated by source worksheet', (
    tester,
  ) async {
    MonthlyRosterSection section({
      required String title,
      required int sheetId,
    }) => MonthlyRosterSection(
      title: title,
      headerRowIndex: 1,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      sourceSpreadsheetId: 'spreadsheet-1',
      sourceSheetId: sheetId,
      sourceSheetTitle: title,
      dateAnomalies: const [
        MonthlyRosterDateAnomaly(
          code: 'duplicate_day',
          columnIndex: 18,
          displayedDay: 30,
          message: 'พบเลขวันที่ 30 ซ้ำในช่วงวันที่ของส่วนนี้',
        ),
      ],
      assignments: const [],
    );

    final report = MonthlyRosterParseReport(
      sections: [
        section(title: 'X-OPD A', sheetId: 1),
        section(title: 'X-OPD B', sheetId: 2),
      ],
      warnings: const [],
      sourceSheetCount: 2,
      sourceFingerprint: 'sha256:source-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(id: 'schedule-1', name: 'November roster'),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.descendant(
        of: find.byKey(const ValueKey('grid-roster-review-list')),
        matching: find.byType(Scrollable),
      ).first;
    final choices = find.text('เลือกวิธีจัดการ');
    expect(choices, findsOneWidget);
    await tester.scrollUntilVisible(
      choices,
      200,
      scrollable: scrollable,
    );
    await tester.ensureVisible(choices);
    await tester.pumpAndSettle();

    await tester.tap(choices.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ข้าม Section นี้ทั้งส่วน'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('X-OPD B'),
      250,
      scrollable: scrollable,
    );
    final secondChoices = find.text('เลือกวิธีจัดการ');
    await tester.ensureVisible(secondChoices);
    await tester.pumpAndSettle();
    await tester.tap(secondChoices);
    await tester.pumpAndSettle();
    await tester.tap(find.text('กลับไปแก้ไฟล์ต้นฉบับและนำเข้าใหม่'));
    await tester.pumpAndSettle();

    await _dragListUntilTextExists(
      tester,
      list: find.byKey(const ValueKey('grid-roster-review-list')),
      target: find.text('X-OPD A'),
      dragOffset: const Offset(0, 500),
    );
    expect(
      find.textContaining('ข้าม Section นี้ทั้งส่วน จะไม่นำรายการเวร'),
      findsOneWidget,
    );
    await _dragListUntilTextExists(
      tester,
      list: find.byKey(const ValueKey('grid-roster-review-list')),
      target: find.text('X-OPD B'),
      dragOffset: const Offset(0, -500),
    );
    expect(
      find.textContaining('กลับไปแก้ไฟล์ต้นฉบับและนำเข้าใหม่ — ยังบันทึก'),
      findsOneWidget,
    );
  });

  testWidgets('reviewer can correct multiple source-backed date columns sequentially and revalidate', (
    tester,
  ) async {
    List<NormalizedCell> row(int rowIndex, List<Object?> values) => [
      for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
        if (values[columnIndex] != null)
          NormalizedCell(
            sheetId: 1,
            sheetTitle: 'X-OPD',
            a1: '',
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: values[columnIndex] is String
                ? values[columnIndex] as String
                : null,
            rawValue: values[columnIndex],
          ),
    ];
    final parsed = const MonthlyRosterSectionParser().parse(
      ShiftParserInput(
        spreadsheetId: 'spreadsheet-1',
        spreadsheetTitle: 'Roster',
        sheetId: 1,
        sheetTitle: 'X-OPD',
        timeZone: 'Asia/Bangkok',
        cells: [
          ...row(0, ['GEN 1 พฤศจิกายน 2569 - 8 พฤศจิกายน 2569']),
          ...row(1, ['วันที่', 1, 2, 3, 4, 4, 6, 6, 8]),
          ...row(2, ['GEN', 'ก', null, null, null, 'ข', null, 'ค', null]),
        ],
      ),
    );
    final parsedSection = parsed.sections.single;
    expect(parsedSection.sourceCells, isNotEmpty);
    expect(parsedSection.startDate, DateTime(2026, 11, 1));
    expect(parsedSection.endDate, DateTime(2026, 11, 8));
    expect(
      parsedSection.dateAnomalies.any((anomaly) => anomaly.columnIndex == 5),
      isTrue,
    );
    final report = MonthlyRosterParseReport(
      sections: parsed.sections,
      warnings: parsed.warnings,
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:source-correction-ui',
      imageProvenance: RosterImageProvenance(
        sourceFileName: 'correction-roster.png',
        originalFingerprint: 'sha256:correction-original',
        croppedFingerprint: 'sha256:source-correction-ui',
        originalWidth: 1600,
        originalHeight: 1200,
        croppedWidth: 800,
        croppedHeight: 600,
        cropRectInOriginalImage: null,
      ),
      sourceObservations: [
        RosterSourceObservation(
          id: 'correction-date-1',
          text: '01/11/2569',
          bounds: RosterSourceBounds(left: .10, top: .10, right: .20, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'correction-date-2',
          text: '02/11/2569',
          bounds: RosterSourceBounds(left: .25, top: .10, right: .35, bottom: .16),
        ),
        RosterSourceObservation(
          id: 'correction-person',
          text: 'Somchai',
          bounds: RosterSourceBounds(left: .10, top: .30, right: .25, bottom: .36),
        ),
        RosterSourceObservation(
          id: 'correction-shift',
          text: 'ก',
          bounds: RosterSourceBounds(left: .25, top: .30, right: .35, bottom: .36),
        ),
      ],
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:source-correction-ui',
      targetScheduleId: 'schedule-1',
      targetScheduleRevision: 'absent:schedule-1',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(id: 'schedule-1', name: 'November roster'),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
          sourceImageBytes: Uint8List.fromList(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );

    final includeAssignment = find.text('นำรายการนี้เข้า Schedule');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: includeAssignment,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(includeAssignment.first);
    await tester.pumpAndSettle();

    // Sections are lazy children. Resolve a live Scrollable for each move;
    // date correction rebuilds the ListView between review steps.
    final anomalyHeading = find.text('พบจุดผิดในหัวตารางวันที่');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: anomalyHeading,
      dragOffset: const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    final ocrLayoutHeading = find.text('OCR Layout / Region ของ Section นี้');
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: ocrLayoutHeading,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    final boundsCanvas = find.byKey(
      const ValueKey('roster-image-cell-bounds-canvas'),
    );
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: boundsCanvas,
      dragOffset: const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'),
      findsOneWidget,
    );

    final firstCorrectionAction = find.byKey(
      const ValueKey('grid-roster-correct-date-1-1-5-duplicate_day'),
    );
    expect(firstCorrectionAction, findsOneWidget);
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: firstCorrectionAction,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(firstCorrectionAction);
    await tester.pumpAndSettle();

    await tester.tap(find.text('5').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ใช้วันที่นี้และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('พบจุดผิดในหัวตารางวันที่'), findsOneWidget);
    // The second duplicate belongs to source column 8 (zero-based 7).
    // Target its stable source-coordinate key rather than relying on widget
    // order among identical action labels.
    final secondCorrectionAction = find.byKey(
      const ValueKey('grid-roster-correct-date-1-1-7-duplicate_day'),
    );
    expect(secondCorrectionAction, findsOneWidget);
    await _dragListUntilTextExists(
      tester,
      list: reviewList,
      target: secondCorrectionAction,
      dragOffset: const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    await tester.tap(secondCorrectionAction);
    await tester.pumpAndSettle();

    await tester.tap(find.text('7').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ใช้วันที่นี้และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('พบจุดผิดในหัวตารางวันที่'), findsNothing);
    expect(find.textContaining('2026-11-05'), findsOneWidget);
    expect(find.textContaining('2026-11-07'), findsOneWidget);
    expect(find.text('กำหนดวันที่คอลัมน์นี้'), findsNothing);
  });
  testWidgets('reviewer can correct a vertical date row and rebuild assignments', (
    tester,
  ) async {
    List<NormalizedCell> row(int rowIndex, List<Object?> values) => [
      for (var columnIndex = 0; columnIndex < values.length; columnIndex++)
        if (values[columnIndex] != null)
          NormalizedCell(
            sheetId: 1,
            sheetTitle: 'Vertical',
            a1: '',
            rowIndex: rowIndex,
            columnIndex: columnIndex,
            text: values[columnIndex] is String
                ? values[columnIndex] as String
                : null,
            rawValue: values[columnIndex],
          ),
    ];
    final parsed = const MonthlyRosterSectionParser().parse(
      ShiftParserInput(
        spreadsheetId: 'spreadsheet-vertical',
        spreadsheetTitle: 'Roster',
        sheetId: 1,
        sheetTitle: 'พฤศจิกายน 2569',
        timeZone: 'Asia/Bangkok',
        cells: [
          ...row(0, [null, 'เวรเช้า']),
          ...row(1, ['ประจำเดือน พฤศจิกายน พ.ศ. 2569']),
          ...row(2, [1, 'นาย ก']),
          ...row(3, [2, 'นาย ข']),
          ...row(4, [2, 'นาย ค']),
          ...row(5, [4, 'นาย ง']),
          ...row(6, [5, 'นาย จ']),
          ...row(7, [6, 'นาย ฉ']),
          ...row(8, [7, 'นาย ช']),
        ],
      ),
    );
    final section = parsed.sections.single;
    expect(section.dateAnomalies, hasLength(1));
    expect(section.dateAnomalies.single.rowIndex, 4);
    final report = MonthlyRosterParseReport(
      sections: parsed.sections,
      warnings: parsed.warnings,
      sourceSheetCount: 1,
      sourceFingerprint: 'sha256:vertical-correction-ui',
    );
    final session = const GridRosterReviewSessionBuilder().build(
      report: report,
      employees: const [],
      shiftTemplates: const [],
      sourceFingerprint: 'sha256:vertical-correction-ui',
      targetScheduleId: 'schedule-vertical',
      targetScheduleRevision: 'absent:schedule-vertical',
    );
    final workflow = GridRosterImportWorkflow(
      scheduleRepository: _UnusedScheduleRepository(),
      journal: GridRosterBundleJournal(store: _MemoryStore()),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GridRosterReviewPage(
          workflow: workflow,
          contextSnapshot: GridRosterImportReviewContext(
            session: session,
            targetSchedule: Schedule(
              id: 'schedule-vertical',
              name: 'Vertical roster',
            ),
            targetExisted: false,
          ),
          employees: const [],
          shiftTemplates: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reviewList = find.byKey(
      const ValueKey('grid-roster-review-list'),
    );
    final reviewScrollable = find.descendant(
      of: reviewList,
      matching: find.byType(Scrollable),
    ).first;
    final anomalyHeading = find.text('พบจุดผิดในหัวตารางวันที่');
    await tester.scrollUntilVisible(
      anomalyHeading,
      200,
      scrollable: reviewScrollable,
    );
    await tester.pumpAndSettle();
    final correction = find.byKey(
      const ValueKey('grid-roster-correct-date-1-2-4-duplicate_date'),
    );
    expect(correction, findsOneWidget);
    await tester.ensureVisible(correction);
    await tester.pumpAndSettle();
    await tester.tap(correction);
    await tester.pumpAndSettle();

    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ใช้วันที่นี้และตรวจตารางใหม่'));
    await tester.pumpAndSettle();

    expect(find.text('พบจุดผิดในหัวตารางวันที่'), findsNothing);
    expect(find.text('กำหนดวันที่แถวนี้'), findsNothing);
  });
  testWidgets(
    'personal layout templates are suggestions and require explicit approval',
    (tester) async {
      final repository = _MemoryTemplateCatalogRepository();
      final service = RosterTemplateCatalogService(
        userNamespaceProvider: () => 'authenticated-user-a',
        repositoryFactory: (_) => repository,
        clock: () => DateTime.utc(2026, 12, 9, 12),
      );
      final section = MonthlyRosterSection(
        title: 'GEN layout',
        headerRowIndex: 8,
        assignments: const [],
        dateColumns: [
          MonthlyRosterDateColumn(
            columnIndex: 4,
            displayedDay: 1,
            date: DateTime(2026, 12, 1),
          ),
          MonthlyRosterDateColumn(
            columnIndex: 5,
            displayedDay: 2,
            date: DateTime(2026, 12, 2),
          ),
        ],
        rosterRows: const [
          MonthlyRosterRow(rowIndex: 10, columnIndex: 2, label: 'เวรเช้า'),
          MonthlyRosterRow(rowIndex: 11, columnIndex: 2, label: 'เวรดึก'),
        ],
      );
      final session = const GridRosterReviewSessionBuilder().build(
        report: MonthlyRosterParseReport(
          sections: [section],
          warnings: const [],
        ),
        employees: const [],
        shiftTemplates: const [],
        sourceFingerprint: 'sha256:personal-template-ui',
        targetScheduleId: 'schedule-template-ui',
        targetScheduleRevision: 'absent:schedule-template-ui',
      );
      final workflow = GridRosterImportWorkflow(
        scheduleRepository: _UnusedScheduleRepository(),
        journal: GridRosterBundleJournal(store: _MemoryStore()),
        templateCatalogService: service,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GridRosterReviewPage(
            workflow: workflow,
            contextSnapshot: GridRosterImportReviewContext(
              session: session,
              targetSchedule: Schedule(
                id: 'schedule-template-ui',
                name: 'Template UI',
              ),
              targetExisted: false,
            ),
            employees: const [],
            shiftTemplates: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Template ส่วนตัว (ใช้เป็นคำแนะนำเท่านั้น)'),
        findsOneWidget,
      );
      final saveLayout = find.text('บันทึกโครงสร้างนี้เป็น Template ส่วนตัว');
      final reviewList = find.byKey(
        const ValueKey('grid-roster-review-list'),
      );
      final reviewScrollable = find.descendant(
        of: reviewList,
        matching: find.byType(Scrollable),
      ).first;

      Future<void> openTemplateDialog() async {
        await tester.scrollUntilVisible(
          saveLayout,
          240,
          scrollable: reviewScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveLayout);
        await tester.pumpAndSettle();
        expect(
          find.text('บันทึก Layout เป็น Template ส่วนตัว'),
          findsOneWidget,
        );
      }

      // Exercise the reverse route transition and controller disposal before
      // reopening the dialog and completing the explicitly approved save.
      await openTemplateDialog();
      await tester.tap(find.text('ยกเลิก'));
      await tester.pumpAndSettle();
      expect(repository.catalog.templates, isEmpty);

      await openTemplateDialog();
      final approval = find.text(
        'ยืนยันว่าตรวจโครงสร้างจากต้นฉบับนี้แล้ว '
        'และอนุญาตให้บันทึกไว้ในขอบเขต Template ที่เลือก',
      );
      await tester.tap(approval);
      await tester.pumpAndSettle();
      await tester.tap(find.text('บันทึก Template'));
      await tester.pumpAndSettle();

      expect(repository.catalog.templates, hasLength(1));
      expect(
        find.text('บันทึก Template แล้ว: GEN layout'),
        findsOneWidget,
      );
    },
  );
}

Future<void> _dragListUntilTextExists(
  WidgetTester tester, {
  required Finder list,
  required Finder target,
  required Offset dragOffset,
  int maxAttempts = 20,
}) async {
  for (var attempt = 0;
      attempt < maxAttempts && target.evaluate().isEmpty;
      attempt++) {
    await tester.drag(list, dragOffset);
    await tester.pumpAndSettle();
  }
  expect(target, findsWidgets);
  // Wait until the lazy child is built before asking Flutter to reveal it.
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
}

class _UnusedScheduleRepository implements ScheduleRepository {
  @override
  Future<Result<Schedule?>> findById(String id) async => const Success(null);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(String scheduleId, DateTime month) async =>
      const Success(null);

  @override
  Future<Result<Schedule>> save(Schedule schedule) async => Success(schedule);

  @override
  Future<Result<void>> delete(String id) async => const Success(null);
}

const _department = Department(id: 'd1', code: 'D1', name: 'Department');
const _employee = Employee(
  id: 'employee-1',
  employeeCode: '001',
  firstName: 'Somchai',
  lastName: 'Example',
  nickname: 'Chai',
  department: _department,
  position: 'Staff',
);