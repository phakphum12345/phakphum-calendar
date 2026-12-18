import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:phakphum_calendar/features/admin/domain/organization_admin_gateway.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_template_catalog_service.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/monthly_roster_section.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_template_catalog_repository.dart';

class _MemoryCatalogRepository implements RosterTemplateCatalogRepository {
  _MemoryCatalogRepository([
    RosterTemplateCatalog? initialCatalog,
  ]) : catalog = initialCatalog ?? RosterTemplateCatalog(const []);

  RosterTemplateCatalog catalog;
  int saveCount = 0;
  Completer<RosterTemplateCatalog>? loadCompleter;
  Completer<void>? loadStarted;

  @override
  Future<RosterTemplateCatalog> load() async {
    final pending = loadCompleter;
    if (pending != null) {
      loadStarted?.complete();
      return pending.future;
    }
    return catalog;
  }

  @override
  Future<RosterTemplateCatalog> save(RosterTemplateCatalog value) async {
    catalog = value;
    saveCount++;
    return catalog;
  }
}

MonthlyRosterSection _section({
  bool withAnomaly = false,
  String firstShiftLabel = 'เวรเช้า',
  String secondShiftLabel = 'เวรดึก',
}) {
  return MonthlyRosterSection(
    title: 'GEN',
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
    rosterRows: [
      MonthlyRosterRow(rowIndex: 10, columnIndex: 2, label: firstShiftLabel),
      MonthlyRosterRow(rowIndex: 11, columnIndex: 2, label: secondShiftLabel),
    ],
    dateAnomalies: withAnomaly
        ? const [
            MonthlyRosterDateAnomaly(
              code: 'duplicate_date',
              message: 'Duplicate date in source.',
            ),
          ]
        : const [],
  );
}

void main() {
  late String? activeUser;
  late Map<String, _MemoryCatalogRepository> repositories;
  late RosterTemplateCatalogService service;

  setUp(() {
    activeUser = 'authenticated-user-a';
    repositories = {};
    service = RosterTemplateCatalogService(
      userNamespaceProvider: () => activeUser,
      repositoryFactory: (namespace) => repositories.putIfAbsent(
        namespace,
        _MemoryCatalogRepository.new,
      ),
      clock: () => DateTime.utc(2026, 12, 9, 12),
    );
  });

  test('promotes a source layout only after explicit approval', () async {
    final section = _section();

    await expectLater(
      service.promoteReviewedSection(
        section: section,
        sourceFingerprint: 'source-a',
        title: 'GEN layout',
        explicitlyApproved: false,
      ),
      throwsStateError,
    );
    expect(repositories['authenticated-user-a']?.saveCount ?? 0, 0);

    final promotion = await service.promoteReviewedSection(
      section: section,
      sourceFingerprint: 'source-a',
      title: 'GEN layout',
      explicitlyApproved: true,
    );

    expect(promotion.status, RosterTemplatePromotionStatus.promoted);
    expect(promotion.template.scope.type, RosterTemplateScopeType.personal);
    expect(
      promotion.template.scope.scopeId,
      'authenticated-user-a',
    );
    expect(repositories['authenticated-user-a']?.saveCount, 1);
  });

  test('offers exact matches only inside the active user scope', () async {
    final section = _section();
    await service.promoteReviewedSection(
      section: section,
      sourceFingerprint: 'source-a',
      title: 'GEN layout',
      explicitlyApproved: true,
    );
    final catalog = await service.loadPersonalCatalog();

    final matches = service.compatibleTemplatesForSection(
      section: section,
      sourceFingerprint: 'different-source-same-layout',
      templates: catalog.templates,
    );
    expect(matches, hasLength(1));

    activeUser = 'authenticated-user-b';
    final otherUserCatalog = await service.loadPersonalCatalog();
    expect(otherUserCatalog.templates, isEmpty);
    expect(
      service.compatibleTemplatesForSection(
        section: section,
        sourceFingerprint: 'different-source-same-layout',
        templates: catalog.templates,
      ),
      isEmpty,
    );
  });

  test('organization catalogs use an isolated scoped repository', () async {
    final organizationRepositories = <String, _MemoryCatalogRepository>{};
    final scopedService = RosterTemplateCatalogService(
      userNamespaceProvider: () => activeUser,
      repositoryFactory: (namespace) => repositories.putIfAbsent(
        namespace,
        _MemoryCatalogRepository.new,
      ),
      scopedRepositoryFactory: (namespace, scope) =>
          organizationRepositories.putIfAbsent(
        '$namespace:${scope.scopeId}',
        () => _MemoryCatalogRepository(RosterTemplateCatalog(const [])),
      ),
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-42',
          name: 'Hospital',
          slug: 'hospital',
          employeeId: 'staff-1',
          role: 'owner',
        ),
      ],
      clock: () => DateTime.utc(2026, 12, 9, 12),
    );
    const organizationScope = RosterTemplateScope(
      type: RosterTemplateScopeType.organization,
      scopeId: 'org-42',
    );

    final promotion = await scopedService.promoteReviewedSection(
      section: _section(),
      sourceFingerprint: 'organization-source',
      title: 'Organization layout',
      explicitlyApproved: true,
      scope: organizationScope,
    );
    final organizationCatalog = await scopedService.loadOrganizationCatalog(
      organizationId: 'org-42',
    );
    final personalCatalog = await scopedService.loadPersonalCatalog();

    expect(promotion.template.scope, organizationScope);
    expect(organizationCatalog.templates.single.scope, organizationScope);
    expect(personalCatalog.templates, isEmpty);
    expect(organizationRepositories.keys.toSet(), {'authenticated-user-a:org-42'});
  });

  test('revoked organization membership blocks cached catalog access', () async {
    var repositoryCreated = false;
    final revokedService = RosterTemplateCatalogService(
      userNamespaceProvider: () => activeUser,
      repositoryFactory: (namespace) => repositories.putIfAbsent(
        namespace,
        _MemoryCatalogRepository.new,
      ),
      scopedRepositoryFactory: (namespace, scope) {
        repositoryCreated = true;
        return _MemoryCatalogRepository();
      },
      organizationMembershipsProvider: () async => const [],
    );

    await expectLater(
      revokedService.loadOrganizationCatalog(organizationId: 'org-42'),
      throwsStateError,
    );
    expect(repositoryCreated, isFalse);
  });

  test('organization scope fails closed without an authorized repository', () async {
    await expectLater(
      service.loadOrganizationCatalog(organizationId: 'org-42'),
      throwsStateError,
    );
  });

  test('semantic duplicate promotion does not create another template', () async {
    final section = _section();
    final first = await service.promoteReviewedSection(
      section: section,
      sourceFingerprint: 'source-a',
      title: 'GEN layout',
      explicitlyApproved: true,
    );
    final duplicate = await service.promoteReviewedSection(
      section: section,
      sourceFingerprint: 'source-b',
      title: 'Another title',
      explicitlyApproved: true,
    );

    expect(first.status, RosterTemplatePromotionStatus.promoted);
    expect(duplicate.status, RosterTemplatePromotionStatus.duplicate);
    expect((await service.loadPersonalCatalog()).templates, hasLength(1));
  });

  test('serializes concurrent promotions so neither user template is lost', () async {
    await Future.wait([
      service.promoteReviewedSection(
        section: _section(),
        sourceFingerprint: 'source-a',
        title: 'GEN layout',
        explicitlyApproved: true,
      ),
      service.promoteReviewedSection(
        section: _section(firstShiftLabel: 'คลินิกเช้า'),
        sourceFingerprint: 'source-b',
        title: 'Clinic layout',
        explicitlyApproved: true,
      ),
    ]);

    final catalog = await service.loadPersonalCatalog();
    expect(catalog.templates, hasLength(2));
    expect(
      catalog.templates.map((template) => template.title).toSet(),
      {'GEN layout', 'Clinic layout'},
    );
  });

  test('does not suggest or learn templates from unresolved date anomalies', () async {
    final section = _section(withAnomaly: true);

    expect(
      service.compatibleTemplatesForSection(
        section: section,
        sourceFingerprint: 'source-a',
        templates: const [],
      ),
      isEmpty,
    );
    await expectLater(
      service.promoteReviewedSection(
        section: section,
        sourceFingerprint: 'source-a',
        title: 'Blocked layout',
        explicitlyApproved: true,
      ),
      throwsStateError,
    );
  });

  test('restores a reviewed revision as a new audited revision', () async {
    final first = await service.promoteReviewedSection(
      section: _section(),
      sourceFingerprint: 'source-a',
      title: 'GEN layout',
      explicitlyApproved: true,
    );
    final second = await service.promoteReviewedSection(
      section: _section(firstShiftLabel: 'คลินิกเช้า'),
      sourceFingerprint: 'source-b',
      title: 'GEN layout',
      explicitlyApproved: true,
      existingTemplateId: first.template.id,
    );
    expect(second.status, RosterTemplatePromotionStatus.revised);
    final current = second.template.current;

    final restored = await service.restoreRevision(
      templateId: first.template.id,
      targetRevision: 1,
      expectedCurrentRevision: current.revision,
      expectedCurrentSemanticFingerprint: current.semanticFingerprint,
      explicitlyApproved: true,
    );

    expect(restored.revisions, hasLength(3));
    expect(restored.current.revision, 3);
    expect(restored.current.layout.shiftLabels, ['เวรเช้า', 'เวรดึก']);
    expect(restored.current.restoredFromRevision, 1);
    expect(restored.current.createdBy, 'authenticated-user-a');
    expect(restored.current.createdAt, DateTime.utc(2026, 12, 9, 12));
    expect(repositories['authenticated-user-a']?.saveCount, 3);
  });

  test('organization members can read catalogs but cannot promote layouts', () async {
    final organizationRepository = _MemoryCatalogRepository();
    final memberService = RosterTemplateCatalogService(
      userNamespaceProvider: () => activeUser,
      repositoryFactory: (namespace) => repositories.putIfAbsent(
        namespace,
        _MemoryCatalogRepository.new,
      ),
      scopedRepositoryFactory: (_, __) => organizationRepository,
      organizationMembershipsProvider: () async => const [
        OrganizationMembership(
          id: 'org-42',
          name: 'Hospital',
          slug: 'hospital',
          employeeId: 'staff-1',
          role: 'member',
        ),
      ],
      clock: () => DateTime.utc(2026, 12, 9, 12),
    );

    await expectLater(
      memberService.promoteReviewedSection(
        section: _section(),
        sourceFingerprint: 'organization-source',
        title: 'Organization layout',
        explicitlyApproved: true,
        scope: const RosterTemplateScope(
          type: RosterTemplateScopeType.organization,
          scopeId: 'org-42',
        ),
      ),
      throwsStateError,
    );
    expect(organizationRepository.saveCount, 0);
  });

  test('restoration rejects stale reviewed current revision without saving', () async {
    final first = await service.promoteReviewedSection(
      section: _section(),
      sourceFingerprint: 'source-a',
      title: 'GEN layout',
      explicitlyApproved: true,
    );
    final second = await service.promoteReviewedSection(
      section: _section(firstShiftLabel: 'คลินิกเช้า'),
      sourceFingerprint: 'source-b',
      title: 'GEN layout',
      explicitlyApproved: true,
      existingTemplateId: first.template.id,
    );
    final repository = repositories['authenticated-user-a']!;
    final before = repository.saveCount;

    await expectLater(
      service.restoreRevision(
        templateId: first.template.id,
        targetRevision: 1,
        expectedCurrentRevision: 1,
        expectedCurrentSemanticFingerprint:
            second.template.current.semanticFingerprint,
        explicitlyApproved: true,
      ),
      throwsStateError,
    );
    expect(repository.saveCount, before);
  });

  test('does not return or save a catalog if the account changes mid-operation', () async {
    final repository = _MemoryCatalogRepository();
    final pendingLoad = Completer<RosterTemplateCatalog>();
    repository.loadCompleter = pendingLoad;
    repository.loadStarted = Completer<void>();
    service = RosterTemplateCatalogService(
      userNamespaceProvider: () => activeUser,
      repositoryFactory: (_) => repository,
      clock: () => DateTime.utc(2026, 12, 9, 12),
    );

    final promotion = service.promoteReviewedSection(
      section: _section(),
      sourceFingerprint: 'source-a',
      title: 'GEN layout',
      explicitlyApproved: true,
    );
    await repository.loadStarted!.future;
    activeUser = 'authenticated-user-b';
    pendingLoad.complete(RosterTemplateCatalog(const []));

    await expectLater(promotion, throwsStateError);
    expect(repository.saveCount, 0);
  });

  test('fails closed when no authenticated user namespace is available', () async {
    activeUser = null;
    expect(service.isAvailable, isFalse);
    await expectLater(service.loadPersonalCatalog(), throwsStateError);
    await expectLater(
      service.promoteReviewedSection(
        section: _section(),
        sourceFingerprint: 'source-a',
        title: 'GEN layout',
        explicitlyApproved: true,
      ),
      throwsStateError,
    );
  });
}
