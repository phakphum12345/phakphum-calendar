import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/domain/entities/schedule_month.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_repository.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/admin/domain/organization_admin_gateway.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_import_workflow.dart';
import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_review_session.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_template_catalog_service.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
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

class _MemoryCatalogRepository implements RosterTemplateCatalogRepository {
  RosterTemplateCatalog catalog = RosterTemplateCatalog(const []);
  int saveCount = 0;

  @override
  Future<RosterTemplateCatalog> load() async => catalog;

  @override
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog value) async {
    catalog = value;
    saveCount++;
    return catalog;
  }
}

class _UnusedScheduleRepository implements ScheduleRepository {
  @override
  Future<Result<Schedule?>> findById(String id) async => const Success(null);

  @override
  Future<Result<ScheduleMonth?>> loadMonth(
    String scheduleId,
    DateTime month,
  ) async => const Success(null);

  @override
  Future<Result<Schedule>> save(Schedule schedule) async => Success(schedule);

  @override
  Future<Result<void>> delete(String id) async => const Success(null);
}

MonthlyRosterSection _section() => MonthlyRosterSection(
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

Future<void> _pumpPage(
  WidgetTester tester, {
  required String role,
  required _MemoryCatalogRepository organizationRepository,
}) async {
  final service = RosterTemplateCatalogService(
    userNamespaceProvider: () => 'authenticated-user-a',
    repositoryFactory: (_) => _MemoryCatalogRepository(),
    scopedRepositoryFactory: (_, scope) {
      expect(scope.type, RosterTemplateScopeType.organization);
      expect(scope.scopeId, 'org-42');
      return organizationRepository;
    },
    organizationMembershipsProvider: () async => [
      OrganizationMembership(
        id: 'org-42',
        name: 'Hospital',
        slug: 'hospital',
        employeeId: 'staff-1',
        role: role,
      ),
    ],
    clock: () => DateTime.utc(2026, 12, 18),
  );
  final section = _section();
  const fingerprint = 'sha256:organization-template-ui';
  final session = const GridRosterReviewSessionBuilder().build(
    report: MonthlyRosterParseReport(
      sections: [section],
      warnings: const [],
      sourceFingerprint: fingerprint,
    ),
    employees: const [],
    shiftTemplates: const [],
    sourceFingerprint: fingerprint,
    targetScheduleId: 'schedule-organization-template',
    targetScheduleRevision: 'absent:schedule-organization-template',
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
            id: 'schedule-organization-template',
            name: 'Organization template UI',
          ),
          targetExisted: false,
        ),
        employees: const [],
        shiftTemplates: const [],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _selectOrganization(WidgetTester tester, String role) async {
  final scopeField = find.byWidgetPredicate(
    (widget) => widget is DropdownButtonFormField<String?>,
  );
  expect(scopeField, findsOneWidget);
  await tester.tap(scopeField);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hospital · $role').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'organization catalog is selected by scope and admin can explicitly promote a reviewed layout',
    (tester) async {
      final organizationRepository = _MemoryCatalogRepository();
      await _pumpPage(
        tester,
        role: 'admin',
        organizationRepository: organizationRepository,
      );

      expect(find.text('ขอบเขต Template'), findsOneWidget);
      await _selectOrganization(tester, 'admin');

      expect(find.text('พบ 0 Template องค์กร'), findsOneWidget);
      final reviewList = find.byKey(
        const ValueKey('grid-roster-review-list'),
      );
      await tester.scrollUntilVisible(
        find.text('GEN layout'),
        180,
        scrollable: find.descendant(
          of: reviewList,
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      final saveLayout = find.text(
        'บันทึกโครงสร้างนี้เป็น Template ขององค์กร Hospital',
      );
      expect(saveLayout, findsOneWidget);
      await tester.ensureVisible(saveLayout);
      await tester.pumpAndSettle();
      await tester.tap(saveLayout);
      await tester.pumpAndSettle();

      expect(find.text('บันทึก Layout เป็น Template ขององค์กร Hospital'), findsOneWidget);
      await tester.tap(
        find.text(
          'ยืนยันว่าตรวจโครงสร้างจากต้นฉบับนี้แล้ว '
          'และอนุญาตให้บันทึกไว้ในขอบเขต Template ที่เลือก',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('บันทึก Template'));
      await tester.pumpAndSettle();

      expect(organizationRepository.saveCount, 1);
      expect(organizationRepository.catalog.templates, hasLength(1));
      expect(
        organizationRepository.catalog.templates.single.scope,
        const RosterTemplateScope(
          type: RosterTemplateScopeType.organization,
          scopeId: 'org-42',
        ),
      );
      expect(
        find.text('บันทึก Template แล้ว: GEN layout'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'organization member can read the selected catalog but cannot promote a template',
    (tester) async {
      final organizationRepository = _MemoryCatalogRepository();
      await _pumpPage(
        tester,
        role: 'member',
        organizationRepository: organizationRepository,
      );

      await _selectOrganization(tester, 'member');

      expect(find.text('พบ 0 Template องค์กร'), findsOneWidget);
      expect(
        find.text(
          'บัญชีนี้อ่าน Template องค์กรได้ แต่การบันทึกต้องมีบทบาท owner หรือ admin',
        ),
        findsOneWidget,
      );
      expect(
        find.text('บันทึกโครงสร้างนี้เป็น Template ขององค์กร Hospital'),
        findsNothing,
      );
      expect(organizationRepository.saveCount, 0);
    },
  );
}
