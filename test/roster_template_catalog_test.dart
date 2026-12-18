import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_grid_axis_mapping.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog.dart';
import 'package:phakphum_calendar/features/shift_parser/infrastructure/shared_preferences_roster_template_catalog_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });


  final scope = RosterTemplateScope(
    type: RosterTemplateScopeType.clinic,
    scopeId: 'clinic-a',
  );

  RosterTemplateCandidate candidate({
    String source = 'source-a',
    String title = 'Roster A',
    int headerRow = 2,
    int firstDateColumn = 4,
    List<String> labels = const ['เวรเช้า', 'เวรบ่าย'],
    List<int> rowOffsets = const [1, 2],
    String reviewer = 'reviewer-1',
    DateTime? reviewedAt,
  }) {
    final reviewTime = reviewedAt ?? DateTime.utc(2026, 12, 9);
    return RosterTemplateCandidate.fromReviewedSection(
      sourceFingerprint: source,
      reviewerId: reviewer,
      reviewedAt: reviewTime,
      section: MonthlyRosterSection(
        title: title,
        headerRowIndex: headerRow,
        assignments: const [],
        orientation: RosterGridOrientation.datesAcrossColumns,
        dateColumns: [
          for (var offset = 0; offset < 3; offset++)
            MonthlyRosterDateColumn(
              columnIndex: firstDateColumn + offset,
              rowIndex: headerRow,
              displayedDay: offset + 1,
              date: DateTime(2026, 8, offset + 1),
            ),
        ],
        rosterRows: [
          for (var index = 0; index < labels.length; index++)
            MonthlyRosterRow(
              rowIndex: headerRow + rowOffsets[index],
              label: labels[index],
            ),
        ],
      ),
    );
  }

  test('learns relative structure, not sheet name, month or absolute position', () {
    final first = candidate();
    final second = candidate(
      source: 'different-source',
      title: 'Another clinic / September 2569',
      headerRow: 17,
      firstDateColumn: 9,
    );

    expect(second.semanticFingerprint, first.semanticFingerprint);
    expect(second.layout.dateAxisOffsets, [0, 1, 2]);
    expect(second.layout.assignmentAxisOffsets, [0, 1]);
  });

  test('learns vertical date and assignment axes from source coordinates', () {
    final section = MonthlyRosterSection(
      title: 'Vertical source',
      headerRowIndex: 0,
      assignments: const [],
      orientation: RosterGridOrientation.datesDownRows,
      dateColumns: [
        MonthlyRosterDateColumn(
          columnIndex: 5,
          rowIndex: 8,
          displayedDay: 1,
          date: DateTime(2026, 8, 1),
        ),
        MonthlyRosterDateColumn(
          columnIndex: 5,
          rowIndex: 9,
          displayedDay: 2,
          date: DateTime(2026, 8, 2),
        ),
      ],
      rosterRows: const [
        MonthlyRosterRow(rowIndex: 8, columnIndex: 3, label: 'เวรเช้า'),
        MonthlyRosterRow(rowIndex: 9, columnIndex: 5, label: 'เวรดึก'),
      ],
    );

    final learned = RosterTemplateCandidate.fromReviewedSection(
      section: section,
      sourceFingerprint: 'vertical-source',
      reviewerId: 'reviewer-vertical',
      reviewedAt: DateTime.utc(2026, 12, 11),
    );

    expect(learned.layout.orientation, RosterGridOrientation.datesDownRows);
    expect(learned.layout.dateAxisOffsets, [0, 1]);
    expect(learned.layout.assignmentAxisOffsets, [0, 2]);
    expect(learned.layout.shiftLabels, ['เวรเช้า', 'เวรดึก']);
  });

  test('same title with different layout semantics is not a duplicate', () {
    final first = candidate();
    final changed = candidate(
      labels: const ['เวรเช้า', 'เวรดึก'],
      rowOffsets: const [1, 4],
    );

    expect(changed.semanticFingerprint, isNot(first.semanticFingerprint));
  });

  test('promotion requires explicit reviewer approval', () {
    final catalog = RosterTemplateCatalog(const []);

    expect(
      () => catalog.promote(
        templateId: 'layout-a',
        title: 'Layout A',
        scope: scope,
        candidate: candidate(),
        reviewedBy: 'reviewer-1',
        reviewedAt: DateTime.utc(2026, 12, 9),
        explicitlyApproved: false,
      ),
      throwsStateError,
    );
  });

  test('semantic duplicates are scoped and do not leak across clinics', () {
    final empty = RosterTemplateCatalog(const []);
    final first = empty.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    final saved = empty.apply(first);
    final duplicate = saved.promote(
      templateId: 'layout-b',
      title: 'Same layout under another name',
      scope: scope,
      candidate: candidate(
        source: 'source-b',
        reviewer: 'reviewer-2',
        reviewedAt: DateTime.utc(2026, 12, 10),
      ),
      reviewedBy: 'reviewer-2',
      reviewedAt: DateTime.utc(2026, 12, 10),
      explicitlyApproved: true,
    );
    expect(duplicate.status, RosterTemplatePromotionStatus.duplicate);
    expect(duplicate.template.id, 'layout-a');

    final otherClinic = RosterTemplateScope(
      type: RosterTemplateScopeType.clinic,
      scopeId: 'clinic-b',
    );
    final isolated = saved.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: otherClinic,
      candidate: candidate(source: 'source-c'),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    expect(isolated.status, RosterTemplatePromotionStatus.promoted);
    expect(saved.visibleTo(otherClinic), isEmpty);
    expect(saved.apply(isolated).visibleTo(otherClinic), hasLength(1));
  });

  test('changed reviewed semantics append an immutable revision', () {
    final catalog = RosterTemplateCatalog(const []);
    final first = catalog.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    final withFirst = catalog.apply(first);
    final revised = withFirst.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(
        labels: const ['เช้า', 'กลางคืน'],
        reviewedAt: DateTime.utc(2026, 12, 10),
      ),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 10),
      explicitlyApproved: true,
    );
    expect(revised.status, RosterTemplatePromotionStatus.revised);
    expect(revised.template.revisions, hasLength(2));
    expect(withFirst.templates.single.revisions, hasLength(1));
    expect(withFirst.apply(revised).templates.single.current.revision, 2);
  });

  test('catalog apply rejects forged promotions and preserves append-only history', () {
    final empty = RosterTemplateCatalog(const []);
    final first = empty.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    final saved = empty.apply(first);

    expect(() => saved.apply(first), throwsArgumentError);

    final revision = saved.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(
        labels: const ['เวรเช้า', 'เวรดึก'],
        reviewedAt: DateTime.utc(2026, 12, 10),
      ),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 10),
      explicitlyApproved: true,
    );
    expect(
      () => RosterTemplateCatalog(const []).apply(revision),
      throwsArgumentError,
    );

    final updated = saved.apply(revision);
    expect(updated.templates.single.revisions, hasLength(2));
    expect(saved.templates.single.revisions, hasLength(1));
  });

  test('restoring a historical revision appends an audited immutable revision', () {
    final empty = RosterTemplateCatalog(const []);
    final first = empty.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    final firstSnapshot = empty.apply(first);
    final second = firstSnapshot.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(
        labels: const ['เวรเช้าใหม่', 'เวรดึกใหม่'],
        reviewer: 'reviewer-2',
        reviewedAt: DateTime.utc(2026, 12, 10),
      ),
      reviewedBy: 'reviewer-2',
      reviewedAt: DateTime.utc(2026, 12, 10),
      explicitlyApproved: true,
    );
    final secondSnapshot = firstSnapshot.apply(second);
    final current = secondSnapshot.templates.single.current;

    final restored = secondSnapshot.restoreRevision(
      templateId: 'layout-a',
      scope: scope,
      targetRevision: 1,
      expectedCurrentRevision: 2,
      expectedCurrentSemanticFingerprint: current.semanticFingerprint,
      restoredBy: 'admin-1',
      restoredAt: DateTime.utc(2026, 12, 11),
      explicitlyApproved: true,
    );
    final record = restored.templates.single;
    expect(record.revisions, hasLength(3));
    expect(record.revisions.first, firstSnapshot.templates.single.current);
    expect(record.revisions[1], secondSnapshot.templates.single.current);
    expect(record.current.layout.shiftLabels, ['เวรเช้า', 'เวรบ่าย']);
    expect(record.current.semanticFingerprint, firstSnapshot.templates.single.current.semanticFingerprint);
    expect(record.current.restoredFromRevision, 1);
    expect(record.current.createdBy, 'admin-1');
    expect(record.current.createdAt, DateTime.utc(2026, 12, 11));

    final decoded = RosterTemplateRevision.fromJson(record.current.toJson());
    expect(decoded.restoredFromRevision, 1);
  });

  test('restoration requires approval and rejects stale current revisions', () {
    final empty = RosterTemplateCatalog(const []);
    final first = empty.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    final firstSnapshot = empty.apply(first);
    final second = firstSnapshot.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(
        labels: const ['เช้าใหม่', 'บ่ายใหม่'],
        reviewedAt: DateTime.utc(2026, 12, 10),
      ),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 10),
      explicitlyApproved: true,
    );
    final snapshot = firstSnapshot.apply(second);
    final current = snapshot.templates.single.current;

    expect(
      () => snapshot.restoreRevision(
        templateId: 'layout-a',
        scope: scope,
        targetRevision: 1,
        expectedCurrentRevision: 2,
        expectedCurrentSemanticFingerprint: current.semanticFingerprint,
        restoredBy: 'reviewer-1',
        restoredAt: DateTime.utc(2026, 12, 11),
        explicitlyApproved: false,
      ),
      throwsStateError,
    );
    expect(
      () => snapshot.restoreRevision(
        templateId: 'layout-a',
        scope: scope,
        targetRevision: 1,
        expectedCurrentRevision: 1,
        expectedCurrentSemanticFingerprint: current.semanticFingerprint,
        restoredBy: 'reviewer-1',
        restoredAt: DateTime.utc(2026, 12, 11),
        explicitlyApproved: true,
      ),
      throwsStateError,
    );
  });

  test('promotion rejects a candidate with a forged semantic fingerprint', () {
    final valid = candidate();
    final forged = RosterTemplateCandidate(
      sourceFingerprint: valid.sourceFingerprint,
      layout: valid.layout,
      semanticFingerprint: 'not-the-layout-fingerprint',
      reviewedBy: valid.reviewedBy,
      reviewedAt: valid.reviewedAt,
    );

    expect(forged.isValid, isFalse);
    expect(
      () => RosterTemplateCatalog(const []).promote(
        templateId: 'layout-forged',
        title: 'Forged Layout',
        scope: scope,
        candidate: forged,
        reviewedBy: forged.reviewedBy,
        reviewedAt: forged.reviewedAt,
        explicitlyApproved: true,
      ),
      throwsArgumentError,
    );
  });

  test('local catalog storage is isolated by authenticated user namespace', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = SharedPreferencesAsync();
    final firstUser = SharedPreferencesRosterTemplateCatalogRepository(
      userNamespace: 'authenticated-user-a',
      preferences: preferences,
    );
    final secondUser = SharedPreferencesRosterTemplateCatalogRepository(
      userNamespace: 'authenticated-user-b',
      preferences: preferences,
    );
    final promotion = RosterTemplateCatalog(const []).promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );

    await firstUser.save(RosterTemplateCatalog(const []).apply(promotion));

    expect(firstUser.storageKey, isNot(secondUser.storageKey));
    expect((await secondUser.load()).templates, isEmpty);
    expect((await firstUser.load()).templates, hasLength(1));
  });

  test('unresolved source date anomalies cannot teach a template', () {
    final section = MonthlyRosterSection(
      title: 'Blocked',
      headerRowIndex: 0,
      assignments: const [],
      dateAnomalies: const [
        MonthlyRosterDateAnomaly(
          code: 'duplicate_date',
          message: 'Duplicate source date.',
        ),
      ],
    );

    expect(
      () => RosterTemplateCandidate.fromReviewedSection(
        section: section,
        sourceFingerprint: 'source-a',
        reviewerId: 'reviewer-1',
        reviewedAt: DateTime.utc(2026, 12, 9),
      ),
      throwsStateError,
    );
  });

  test('catalog codec and repository preserve revisions and scope', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = SharedPreferencesRosterTemplateCatalogRepository(
      userNamespace: 'authenticated-user-a',
      preferences: SharedPreferencesAsync(),
    );
    final catalog = RosterTemplateCatalog(const []);
    final promotion = catalog.promote(
      templateId: 'layout-a',
      title: 'Layout A',
      scope: scope,
      candidate: candidate(),
      reviewedBy: 'reviewer-1',
      reviewedAt: DateTime.utc(2026, 12, 9),
      explicitlyApproved: true,
    );
    final saved = await repository.save(catalog.apply(promotion));
    final loaded = await repository.load();

    expect(saved.templates.single.current.semanticFingerprint,
        loaded.templates.single.current.semanticFingerprint);
    expect(loaded.templates.single.scope, scope);
    expect(loaded.templates.single.revisions.single.createdBy, 'reviewer-1');
  });
}
