import 'dart:async';

import '../../admin/domain/organization_admin_gateway.dart';

import '../domain/monthly_roster_section.dart';
import '../domain/roster_template_catalog.dart';
import '../domain/roster_template_catalog_repository.dart';
import '../../configuration/domain/configuration_sync_metadata.dart';
import '../infrastructure/backend_roster_template_catalog_repository.dart';

/// Source-first, personal-scope template discovery and explicit promotion.
///
/// Templates are suggestions only: this service never parses a source or
/// changes a section to fit a stored template. Every comparison is made after
/// the parser has produced a source-backed section.
class RosterTemplateCatalogService {
  RosterTemplateCatalogService({
    required this.userNamespaceProvider,
    required this.repositoryFactory,
    this.scopedRepositoryFactory,
    this.organizationMembershipsProvider,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final String? Function() userNamespaceProvider;
  final RosterTemplateCatalogRepository Function(String userNamespace)
  repositoryFactory;
  final RosterTemplateCatalogRepository Function(
    String userNamespace,
    RosterTemplateScope scope,
  )? scopedRepositoryFactory;
  final Future<List<OrganizationMembership>> Function()?
  organizationMembershipsProvider;
  final DateTime Function() clock;

  static final Map<String, Future<void>> _mutationTails = {};

  String? get authenticatedUserNamespace {
    final value = userNamespaceProvider()?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  bool get isAvailable => authenticatedUserNamespace != null;

  Future<RosterTemplateCatalog> loadPersonalCatalog() =>
      loadCatalog();

  /// Lists only active organization memberships returned by the authenticated API.
  Future<List<OrganizationMembership>> loadAvailableOrganizations() async {
    final userNamespace = _requireUserNamespace();
    final provider = organizationMembershipsProvider;
    if (provider == null) return const [];
    final organizations = await provider();
    _ensureUserNamespaceUnchanged(userNamespace);
    return List.unmodifiable(
      organizations.where((organization) => organization.id.trim().isNotEmpty),
    );
  }

  Future<RosterTemplateCatalog> loadOrganizationCatalog({
    required String organizationId,
  }) => loadCatalog(
    scope: RosterTemplateScope(
      type: RosterTemplateScopeType.organization,
      scopeId: organizationId,
    ),
  );

  /// Loads a catalog only through the repository bound to its exact scope.
  Future<RosterTemplateCatalog> loadCatalog({
    RosterTemplateScope? scope,
  }) async {
    final userNamespace = _requireUserNamespace();
    final resolvedScope = _scopeForUser(userNamespace, scope);
    await _ensureScopeMembership(userNamespace, resolvedScope);
    final catalog = await _repositoryForScope(userNamespace, resolvedScope).load();
    _ensureUserNamespaceUnchanged(userNamespace);
    return RosterTemplateCatalog(catalog.visibleTo(resolvedScope));
  }

  Future<ConfigurationSyncMetadata?> loadSyncMetadata({
    RosterTemplateScope? scope,
  }) async {
    final userNamespace = _requireUserNamespace();
    final resolvedScope = _scopeForUser(userNamespace, scope);
    await _ensureScopeMembership(userNamespace, resolvedScope);
    final repository = _repositoryForScope(userNamespace, resolvedScope);
    if (repository is! BackendRosterTemplateCatalogRepository) return null;
    final metadata = await repository.loadSyncMetadata();
    _ensureUserNamespaceUnchanged(userNamespace);
    return metadata;
  }

  Future<RosterTemplateCatalog> loadRemoteSnapshot({
    RosterTemplateScope? scope,
  }) async {
    final userNamespace = _requireUserNamespace();
    final resolvedScope = _scopeForUser(userNamespace, scope);
    await _ensureScopeMembership(userNamespace, resolvedScope);
    final repository = _repositoryForScope(userNamespace, resolvedScope);
    if (repository is! BackendRosterTemplateCatalogRepository) {
      throw StateError('Remote conflict comparison requires the Laravel backend.');
    }
    final remote = await repository.loadRemoteSnapshot();
    _ensureUserNamespaceUnchanged(userNamespace);
    return RosterTemplateCatalog(remote.visibleTo(resolvedScope));
  }

  Future<RosterTemplateCatalog> migrateLocalData({
    RosterTemplateScope? scope,
    required bool explicitlyApproved,
    required RosterTemplateCatalog expectedCatalog,
  }) async {
    final userNamespace = _requireUserNamespace();
    final resolvedScope = _scopeForUser(userNamespace, scope);
    await _ensureScopeMembership(
      userNamespace,
      resolvedScope,
      requireManager: true,
    );
    final repository = _repositoryForScope(userNamespace, resolvedScope);
    if (repository is! BackendRosterTemplateCatalogRepository) {
      throw StateError('Roster catalog migration requires the Laravel backend.');
    }
    await repository.migrateLocalData(
      explicitlyApproved: explicitlyApproved,
      expectedCatalog: expectedCatalog,
    );
    _ensureUserNamespaceUnchanged(userNamespace);
    return loadCatalog(scope: resolvedScope);
  }

  Future<void> resolveConflict({
    RosterTemplateScope? scope,
    required bool useRemote,
  }) async {
    final userNamespace = _requireUserNamespace();
    final resolvedScope = _scopeForUser(userNamespace, scope);
    await _ensureScopeMembership(
      userNamespace,
      resolvedScope,
      requireManager: !useRemote,
    );
    final repository = _repositoryForScope(userNamespace, resolvedScope);
    if (repository is! BackendRosterTemplateCatalogRepository) {
      throw StateError('Roster catalog conflict resolution requires the Laravel backend.');
    }
    await repository.resolveConflict(useRemote: useRemote);
    _ensureUserNamespaceUnchanged(userNamespace);
  }

  Future<bool> recoverAmbiguousWrite({
    RosterTemplateScope? scope,
  }) async {
    final userNamespace = _requireUserNamespace();
    final resolvedScope = _scopeForUser(userNamespace, scope);
    await _ensureScopeMembership(userNamespace, resolvedScope);
    final repository = _repositoryForScope(userNamespace, resolvedScope);
    if (repository is! BackendRosterTemplateCatalogRepository) {
      throw StateError('Roster catalog recovery requires the Laravel backend.');
    }
    final recovered = await repository.recoverAmbiguousWrite();
    _ensureUserNamespaceUnchanged(userNamespace);
    return recovered;
  }

  /// Returns exact semantic matches without applying or mutating any template.
  List<RosterTemplateRecord> compatibleTemplatesForSection({
    required MonthlyRosterSection section,
    required String sourceFingerprint,
    required Iterable<RosterTemplateRecord> templates,
    RosterTemplateScope? scope,
  }) {
    final userNamespace = authenticatedUserNamespace;
    if (userNamespace == null) return const [];

    final RosterTemplateCandidate candidate;
    try {
      candidate = _candidate(
        section: section,
        sourceFingerprint: sourceFingerprint,
        userNamespace: userNamespace,
        reviewedAt: clock().toUtc(),
      );
    } on StateError {
      // An anomalous or structurally incomplete source cannot claim a match.
      return const [];
    }

    final resolvedScope = _scopeForUser(userNamespace, scope);
    return List.unmodifiable(
      templates.where(
        (template) =>
            template.scope == resolvedScope &&
            template.current.semanticFingerprint ==
                candidate.semanticFingerprint,
      ),
    );
  }

  /// Promotes a reviewed source layout only after explicit reviewer approval.
  Future<RosterTemplatePromotion> promoteReviewedSection({
    required MonthlyRosterSection section,
    required String sourceFingerprint,
    required String title,
    required bool explicitlyApproved,
    String? existingTemplateId,
    RosterTemplateScope? scope,
  }) async {
    final userNamespace = _requireUserNamespace();
    return _withUserMutationLock(userNamespace, () async {
      _ensureUserNamespaceUnchanged(userNamespace);
      final reviewedAt = clock().toUtc();
      final candidate = _candidate(
        section: section,
        sourceFingerprint: sourceFingerprint,
        userNamespace: userNamespace,
        reviewedAt: reviewedAt,
      );
      final resolvedScope = _scopeForUser(userNamespace, scope);
      await _ensureScopeMembership(
        userNamespace,
        resolvedScope,
        requireManager: true,
      );
      final catalogRepository = _repositoryForScope(userNamespace, resolvedScope);
      final catalog = await catalogRepository.load();
      _ensureUserNamespaceUnchanged(userNamespace);
      final templateId =
          existingTemplateId ??
          'layout-${candidate.semanticFingerprint.substring(0, 24)}';
      final promotion = catalog.promote(
        templateId: templateId,
        title: title,
        scope: resolvedScope,
        candidate: candidate,
        reviewedBy: userNamespace,
        reviewedAt: reviewedAt,
        explicitlyApproved: explicitlyApproved,
      );
      await catalogRepository.save(catalog.apply(promotion));
      _ensureUserNamespaceUnchanged(userNamespace);
      return promotion;
    });
  }

  /// Restores a reviewed historical layout by appending a new immutable
  /// revision. The expected current revision and fingerprint prevent a stale
  /// history dialog from replacing a newer template.
  Future<RosterTemplateRecord> restoreRevision({
    required String templateId,
    required int targetRevision,
    required int expectedCurrentRevision,
    required String expectedCurrentSemanticFingerprint,
    required bool explicitlyApproved,
    RosterTemplateScope? scope,
  }) async {
    final userNamespace = _requireUserNamespace();
    return _withUserMutationLock(userNamespace, () async {
      _ensureUserNamespaceUnchanged(userNamespace);
      final resolvedScope = _scopeForUser(userNamespace, scope);
      await _ensureScopeMembership(
        userNamespace,
        resolvedScope,
        requireManager: true,
      );
      final repository = _repositoryForScope(userNamespace, resolvedScope);
      final catalog = await repository.load();
      _ensureUserNamespaceUnchanged(userNamespace);
      final restoredCatalog = catalog.restoreRevision(
        templateId: templateId,
        scope: resolvedScope,
        targetRevision: targetRevision,
        expectedCurrentRevision: expectedCurrentRevision,
        expectedCurrentSemanticFingerprint:
            expectedCurrentSemanticFingerprint,
        restoredBy: userNamespace,
        restoredAt: clock().toUtc(),
        explicitlyApproved: explicitlyApproved,
      );
      final restored = restoredCatalog.templates.firstWhere(
        (template) =>
            template.id == templateId && template.scope == resolvedScope,
      );
      await repository.save(restoredCatalog);
      _ensureUserNamespaceUnchanged(userNamespace);
      return restored;
    });
  }

  RosterTemplateCandidate _candidate({
    required MonthlyRosterSection section,
    required String sourceFingerprint,
    required String userNamespace,
    required DateTime reviewedAt,
  }) {
    if (sourceFingerprint.trim().isEmpty) {
      throw ArgumentError.value(sourceFingerprint, 'sourceFingerprint');
    }
    return RosterTemplateCandidate.fromReviewedSection(
      section: section,
      sourceFingerprint: sourceFingerprint,
      reviewerId: userNamespace,
      reviewedAt: reviewedAt,
    );
  }

  Future<T> _withUserMutationLock<T>(
    String userNamespace,
    Future<T> Function() action,
  ) async {
    final previous = _mutationTails[userNamespace] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = completer.future;
    _mutationTails[userNamespace] = next;
    await previous;
    try {
      return await action();
    } finally {
      completer.complete();
      if (identical(_mutationTails[userNamespace], next)) {
        _mutationTails.remove(userNamespace);
      }
    }
  }

  void _ensureUserNamespaceUnchanged(String expectedNamespace) {
    if (authenticatedUserNamespace != expectedNamespace) {
      throw StateError(
        'The authenticated account changed during the roster template operation.',
      );
    }
  }

  String _requireUserNamespace() {
    final value = authenticatedUserNamespace;
    if (value == null) {
      throw StateError(
        'Sign in with an authenticated account before using personal roster templates.',
      );
    }
    return value;
  }

  RosterTemplateScope _personalScope(String userNamespace) =>
      RosterTemplateScope(
        type: RosterTemplateScopeType.personal,
        scopeId: userNamespace,
      );

  RosterTemplateScope _scopeForUser(
    String userNamespace,
    RosterTemplateScope? requested,
  ) {
    final scope = requested ?? _personalScope(userNamespace);
    if (!scope.isValid) {
      throw ArgumentError.value(scope.scopeId, 'scope.scopeId');
    }
    switch (scope.type) {
      case RosterTemplateScopeType.personal:
        if (scope.scopeId.trim() != userNamespace) {
          throw StateError('A personal roster catalog must belong to the signed-in account.');
        }
        break;
      case RosterTemplateScopeType.organization:
        if (scopedRepositoryFactory == null) {
          throw StateError('Organization roster catalogs require an authorized backend repository.');
        }
        break;
      case RosterTemplateScopeType.clinic:
      case RosterTemplateScopeType.unit:
      case RosterTemplateScopeType.department:
        throw StateError('This roster catalog scope is not supported by the current backend API.');
    }
    return scope;
  }

  Future<void> _ensureScopeMembership(
    String userNamespace,
    RosterTemplateScope scope, {
    bool requireManager = false,
  }) async {
    if (scope.type != RosterTemplateScopeType.organization) return;
    final provider = organizationMembershipsProvider;
    if (provider == null) {
      throw StateError('Organization membership could not be verified.');
    }
    final memberships = await provider();
    _ensureUserNamespaceUnchanged(userNamespace);
    final membership = memberships
        .where((item) => item.id == scope.scopeId)
        .firstOrNull;
    if (membership == null) {
      throw StateError(
        'บัญชีนี้ไม่มีสิทธิ์เข้าถึง Catalog ขององค์กรที่เลือกแล้ว',
      );
    }
    if (requireManager && !membership.canReviewRequests) {
      throw StateError(
        'การแก้ไข Template ขององค์กรต้องใช้บทบาท owner หรือ admin',
      );
    }
  }

  RosterTemplateCatalogRepository _repositoryForScope(
    String userNamespace,
    RosterTemplateScope scope,
  ) {
    if (scope.type == RosterTemplateScopeType.personal) {
      return repositoryFactory(userNamespace);
    }
    return scopedRepositoryFactory!(userNamespace, scope);
  }
}
