import 'dart:async';

import '../domain/monthly_roster_section.dart';
import '../domain/roster_template_catalog.dart';
import '../domain/roster_template_catalog_repository.dart';

/// Source-first, personal-scope template discovery and explicit promotion.
///
/// Templates are suggestions only: this service never parses a source or
/// changes a section to fit a stored template. Every comparison is made after
/// the parser has produced a source-backed section.
class RosterTemplateCatalogService {
  RosterTemplateCatalogService({
    required this.userNamespaceProvider,
    required this.repositoryFactory,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final String? Function() userNamespaceProvider;
  final RosterTemplateCatalogRepository Function(String userNamespace)
  repositoryFactory;
  final DateTime Function() clock;

  static final Map<String, Future<void>> _mutationTails = {};

  String? get authenticatedUserNamespace {
    final value = userNamespaceProvider()?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  bool get isAvailable => authenticatedUserNamespace != null;

  Future<RosterTemplateCatalog> loadPersonalCatalog() async {
    final userNamespace = _requireUserNamespace();
    final catalog = await repositoryFactory(userNamespace).load();
    _ensureUserNamespaceUnchanged(userNamespace);
    return RosterTemplateCatalog(
      catalog.visibleTo(_personalScope(userNamespace)),
    );
  }

  /// Returns exact semantic matches without applying or mutating any template.
  List<RosterTemplateRecord> compatibleTemplatesForSection({
    required MonthlyRosterSection section,
    required String sourceFingerprint,
    required Iterable<RosterTemplateRecord> templates,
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

    final scope = _personalScope(userNamespace);
    return List.unmodifiable(
      templates.where(
        (template) =>
            template.scope == scope &&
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
      final scope = _personalScope(userNamespace);
      final catalogRepository = repositoryFactory(userNamespace);
      final catalog = await catalogRepository.load();
      _ensureUserNamespaceUnchanged(userNamespace);
      final templateId =
          existingTemplateId ??
          'layout-${candidate.semanticFingerprint.substring(0, 24)}';
      final promotion = catalog.promote(
        templateId: templateId,
        title: title,
        scope: scope,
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
}
