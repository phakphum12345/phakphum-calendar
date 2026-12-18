import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'monthly_roster_section.dart';
import 'roster_grid_axis_mapping.dart';

/// Access boundary for a reusable layout. A template is never globally visible
/// merely because two rosters happen to share labels or a worksheet name.
enum RosterTemplateScopeType {
  personal,
  clinic,
  unit,
  department,
  organization,
}

class RosterTemplateScope {
  const RosterTemplateScope({
    required this.type,
    required this.scopeId,
  });

  final RosterTemplateScopeType type;
  final String scopeId;

  String get key => '${type.name}:${scopeId.trim()}';

  bool get isValid => scopeId.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is RosterTemplateScope &&
      other.type == type &&
      other.scopeId.trim() == scopeId.trim();

  @override
  int get hashCode => Object.hash(type, scopeId.trim());
}

/// Relative structural evidence learned from one reviewed source section.
/// Absolute worksheet coordinates, sheet names, month and staff names are
/// deliberately excluded so a profile cannot lock a future source to a grid.
class RosterTemplateLayout {
  RosterTemplateLayout({
    required this.orientation,
    required Iterable<int> dateAxisOffsets,
    required Iterable<int> assignmentAxisOffsets,
    required Iterable<String> shiftLabels,
  }) : dateAxisOffsets = List.unmodifiable(dateAxisOffsets.toSet().toList()..sort()),
       assignmentAxisOffsets = List.unmodifiable(
         assignmentAxisOffsets.toSet().toList()..sort(),
       ),
       shiftLabels = List.unmodifiable(shiftLabels.map(_normalizeLabel));

  final RosterGridOrientation orientation;
  final List<int> dateAxisOffsets;
  final List<int> assignmentAxisOffsets;
  final List<String> shiftLabels;

  Map<String, Object?> toJson() => {
    'orientation': orientation.name,
    'dateAxisOffsets': dateAxisOffsets,
    'assignmentAxisOffsets': assignmentAxisOffsets,
    'shiftLabels': shiftLabels,
  };

  factory RosterTemplateLayout.fromJson(Map<String, Object?> json) {
    final orientation = RosterGridOrientation.values
        .where((value) => value.name == json['orientation'])
        .firstOrNull;
    final dates = json['dateAxisOffsets'];
    final assignments = json['assignmentAxisOffsets'];
    final labels = json['shiftLabels'];
    if (orientation == null ||
        dates is! List ||
        dates.any((value) => value is! int || value < 0) ||
        assignments is! List ||
        assignments.any((value) => value is! int || value < 0) ||
        labels is! List ||
        labels.any((value) => value is! String)) {
      throw const FormatException('Invalid roster template layout.');
    }
    return RosterTemplateLayout(
      orientation: orientation,
      dateAxisOffsets: dates.cast<int>(),
      assignmentAxisOffsets: assignments.cast<int>(),
      shiftLabels: labels.cast<String>(),
    );
  }
}

/// A proposal derived only from retained parser evidence. It is not reusable
/// until a reviewer explicitly promotes it into a scoped catalog.
class RosterTemplateCandidate {
  const RosterTemplateCandidate({
    required this.sourceFingerprint,
    required this.layout,
    required this.semanticFingerprint,
    required this.reviewedBy,
    required this.reviewedAt,
  });

  final String sourceFingerprint;
  final RosterTemplateLayout layout;
  final String semanticFingerprint;
  final String reviewedBy;
  final DateTime reviewedAt;

  bool get isValid =>
      sourceFingerprint.trim().isNotEmpty &&
      reviewedBy.trim().isNotEmpty &&
      layout.dateAxisOffsets.isNotEmpty &&
      layout.assignmentAxisOffsets.isNotEmpty &&
      layout.shiftLabels.isNotEmpty &&
      semanticFingerprint == _rosterTemplateSemanticFingerprint(layout);

  factory RosterTemplateCandidate.fromReviewedSection({
    required MonthlyRosterSection section,
    required String sourceFingerprint,
    required String reviewerId,
    required DateTime reviewedAt,
  }) {
    if (section.dateAnomalies.isNotEmpty) {
      throw StateError(
        'A section with unresolved date anomalies cannot teach a reusable template.',
      );
    }
    if (sourceFingerprint.trim().isEmpty || reviewerId.trim().isEmpty) {
      throw ArgumentError('Source fingerprint and reviewer identity are required.');
    }
    if (section.dateColumns.isEmpty || section.rosterRows.isEmpty) {
      throw StateError(
        'The section lacks source-backed date or shift-row structure.',
      );
    }

    final isHorizontal =
        section.orientation == RosterGridOrientation.datesAcrossColumns;
    final dateCoordinates = section.dateColumns
        .map((item) => isHorizontal ? item.columnIndex : item.rowIndex)
        .whereType<int>()
        .toList();
    if (dateCoordinates.length != section.dateColumns.length) {
      throw StateError('The date-axis coordinates are incomplete.');
    }
    final assignmentCoordinates = section.rosterRows
        .map((item) => isHorizontal ? item.rowIndex : item.columnIndex)
        .whereType<int>()
        .toList();
    if (assignmentCoordinates.length != section.rosterRows.length) {
      throw StateError('The assignment-axis coordinates are incomplete.');
    }
    final dateOrigin = dateCoordinates.reduce((a, b) => a < b ? a : b);
    final assignmentOrigin = assignmentCoordinates.reduce(
      (a, b) => a < b ? a : b,
    );
    final layout = RosterTemplateLayout(
      orientation: section.orientation,
      dateAxisOffsets: dateCoordinates.map((value) => value - dateOrigin),
      assignmentAxisOffsets: assignmentCoordinates.map(
        (value) => value - assignmentOrigin,
      ),
      shiftLabels: section.rosterRows.map((row) => row.label),
    );
    return RosterTemplateCandidate(
      sourceFingerprint: sourceFingerprint,
      layout: layout,
      semanticFingerprint: _rosterTemplateSemanticFingerprint(layout),
      reviewedBy: reviewerId.trim(),
      reviewedAt: reviewedAt.toUtc(),
    );
  }
}

class RosterTemplateRevision {
  const RosterTemplateRevision({
    required this.revision,
    required this.semanticFingerprint,
    required this.layout,
    required this.sourceFingerprint,
    required this.createdBy,
    required this.createdAt,
    this.restoredFromRevision,
  });

  final int revision;
  final String semanticFingerprint;
  final RosterTemplateLayout layout;
  final String sourceFingerprint;
  final String createdBy;
  final DateTime createdAt;
  /// The historical revision this new append-only revision restores, if any.
  final int? restoredFromRevision;

  Map<String, Object?> toJson() => {
    'revision': revision,
    'semanticFingerprint': semanticFingerprint,
    'layout': layout.toJson(),
    'sourceFingerprint': sourceFingerprint,
    'createdBy': createdBy,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (restoredFromRevision != null)
      'restoredFromRevision': restoredFromRevision,
  };

  factory RosterTemplateRevision.fromJson(Map<String, Object?> json) {
    final revision = json['revision'];
    final fingerprint = json['semanticFingerprint'];
    final source = json['sourceFingerprint'];
    final author = json['createdBy'];
    final timestamp = DateTime.tryParse('${json['createdAt']}');
    final restoredFromRevision = json['restoredFromRevision'];
    final rawLayout = json['layout'];
    if (revision is! int ||
        revision < 1 ||
        fingerprint is! String ||
        fingerprint.isEmpty ||
        source is! String ||
        source.isEmpty ||
        author is! String ||
        author.isEmpty ||
        timestamp == null ||
        (restoredFromRevision != null &&
            (restoredFromRevision is! int ||
                restoredFromRevision < 1 ||
                restoredFromRevision >= revision)) ||
        rawLayout is! Map<String, Object?>) {
      throw const FormatException('Invalid roster template revision.');
    }
    return RosterTemplateRevision(
      revision: revision,
      semanticFingerprint: fingerprint,
      layout: RosterTemplateLayout.fromJson(rawLayout),
      sourceFingerprint: source,
      createdBy: author,
      createdAt: timestamp.toUtc(),
      restoredFromRevision: restoredFromRevision as int?,
    );
  }
}

/// Immutable template identity with append-only revisions.
class RosterTemplateRecord {
  RosterTemplateRecord({
    required this.id,
    required this.title,
    required this.scope,
    required Iterable<RosterTemplateRevision> revisions,
  }) : revisions = List.unmodifiable(revisions) {
    if (id.trim().isEmpty ||
        title.trim().isEmpty ||
        !scope.isValid ||
        this.revisions.isEmpty) {
      throw ArgumentError('Roster template identity is incomplete.');
    }
    for (var index = 0; index < this.revisions.length; index++) {
      if (this.revisions[index].revision != index + 1) {
        throw ArgumentError('Roster template revisions must be contiguous.');
      }
    }
  }

  final String id;
  final String title;
  final RosterTemplateScope scope;
  final List<RosterTemplateRevision> revisions;

  RosterTemplateRevision get current => revisions.last;

  RosterTemplateRecord append(RosterTemplateRevision revision) {
    if (revision.revision != revisions.length + 1) {
      throw ArgumentError('A revision must append to the current history.');
    }
    return RosterTemplateRecord(
      id: id,
      title: title,
      scope: scope,
      revisions: [...revisions, revision],
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'scope': {'type': scope.type.name, 'scopeId': scope.scopeId},
    'revisions': revisions.map((revision) => revision.toJson()).toList(),
  };

  factory RosterTemplateRecord.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final title = json['title'];
    final rawScope = json['scope'];
    final rawRevisions = json['revisions'];
    if (id is! String ||
        title is! String ||
        rawScope is! Map<String, Object?> ||
        rawRevisions is! List ||
        rawRevisions.any((value) => value is! Map<String, Object?>)) {
      throw const FormatException('Invalid roster template record.');
    }
    final type = RosterTemplateScopeType.values
        .where((value) => value.name == rawScope['type'])
        .firstOrNull;
    if (type == null || rawScope['scopeId'] is! String) {
      throw const FormatException('Invalid roster template scope.');
    }
    return RosterTemplateRecord(
      id: id,
      title: title,
      scope: RosterTemplateScope(
        type: type,
        scopeId: rawScope['scopeId'] as String,
      ),
      revisions: rawRevisions
          .cast<Map<String, Object?>>()
          .map(RosterTemplateRevision.fromJson),
    );
  }
}

enum RosterTemplatePromotionStatus { promoted, revised, duplicate }

class RosterTemplatePromotion {
  const RosterTemplatePromotion({
    required this.status,
    required this.template,
  });

  final RosterTemplatePromotionStatus status;
  final RosterTemplateRecord template;
}

/// Scoped catalog with explicit reviewer promotion and semantic deduplication.
class RosterTemplateCatalog {
  RosterTemplateCatalog(Iterable<RosterTemplateRecord> templates)
    : templates = List.unmodifiable(templates) {
    final identities = <String>{};
    for (final template in this.templates) {
      if (!identities.add('${template.scope.key}:${template.id}')) {
        throw ArgumentError('Duplicate roster template identity in scope.');
      }
    }
  }

  final List<RosterTemplateRecord> templates;

  List<RosterTemplateRecord> visibleTo(RosterTemplateScope scope) =>
      List.unmodifiable(templates.where((item) => item.scope == scope));

  RosterTemplateCatalog apply(RosterTemplatePromotion promotion) {
    final index = templates.indexWhere(
      (item) =>
          item.scope == promotion.template.scope &&
          item.id == promotion.template.id,
    );
    final values = List<RosterTemplateRecord>.of(templates);
    if (promotion.status == RosterTemplatePromotionStatus.promoted) {
      if (index != -1 ||
          promotion.template.revisions.length != 1 ||
          promotion.template.current.revision != 1) {
        throw ArgumentError(
          'A promoted template must be a new identity with revision 1.',
        );
      }
      values.add(promotion.template);
    } else if (promotion.status == RosterTemplatePromotionStatus.revised) {
      if (index == -1) {
        throw ArgumentError(
          'A revised template must already exist in this catalog.',
        );
      }
      final existing = templates[index];
      final next = promotion.template;
      if (next.title != existing.title ||
          next.revisions.length != existing.revisions.length + 1 ||
          next.current.revision != existing.current.revision + 1 ||
          next.current.semanticFingerprint ==
              existing.current.semanticFingerprint) {
        throw ArgumentError(
          'A revision must append one changed version to the existing template.',
        );
      }
      for (var revisionIndex = 0;
          revisionIndex < existing.revisions.length;
          revisionIndex++) {
        if (jsonEncode(existing.revisions[revisionIndex].toJson()) !=
            jsonEncode(next.revisions[revisionIndex].toJson())) {
          throw ArgumentError('Existing template revisions are immutable.');
        }
      }
      values[index] = next;
    } else {
      if (index == -1 ||
          templates[index].current.semanticFingerprint !=
              promotion.template.current.semanticFingerprint) {
        throw ArgumentError(
          'A duplicate promotion must resolve to an existing semantic match.',
        );
      }
      return this;
    }
    return RosterTemplateCatalog(values);
  }

  /// Restores a historical layout by appending a new revision. Existing
  /// revisions are immutable and the current revision is checked before the
  /// restore is accepted, so a stale review cannot overwrite a newer edit.
  RosterTemplateCatalog restoreRevision({
    required String templateId,
    required RosterTemplateScope scope,
    required int targetRevision,
    required int expectedCurrentRevision,
    required String expectedCurrentSemanticFingerprint,
    required String restoredBy,
    required DateTime restoredAt,
    required bool explicitlyApproved,
  }) {
    if (!explicitlyApproved) {
      throw StateError('A reviewer must explicitly approve revision restoration.');
    }
    if (templateId.trim().isEmpty ||
        !scope.isValid ||
        targetRevision < 1 ||
        expectedCurrentRevision < 1 ||
        expectedCurrentSemanticFingerprint.trim().isEmpty ||
        restoredBy.trim().isEmpty) {
      throw ArgumentError('Revision restoration evidence is incomplete.');
    }
    final index = templates.indexWhere(
      (item) => item.scope == scope && item.id == templateId,
    );
    if (index == -1) {
      throw StateError('The roster template no longer exists in this scope.');
    }
    final current = templates[index];
    if (current.current.revision != expectedCurrentRevision ||
        current.current.semanticFingerprint !=
            expectedCurrentSemanticFingerprint) {
      throw StateError(
        'The roster template changed after its revision history was reviewed.',
      );
    }
    final target = current.revisions
        .where((revision) => revision.revision == targetRevision)
        .firstOrNull;
    if (target == null || targetRevision >= current.current.revision) {
      throw ArgumentError('Only an existing historical revision can be restored.');
    }
    if (target.semanticFingerprint !=
        _rosterTemplateSemanticFingerprint(target.layout)) {
      throw StateError('The historical revision has invalid semantic evidence.');
    }
    if (target.semanticFingerprint == current.current.semanticFingerprint) {
      throw StateError('The selected revision already matches the current layout.');
    }

    final restored = RosterTemplateRevision(
      revision: current.revisions.length + 1,
      semanticFingerprint: target.semanticFingerprint,
      layout: target.layout,
      sourceFingerprint: target.sourceFingerprint,
      createdBy: restoredBy.trim(),
      createdAt: restoredAt.toUtc(),
      restoredFromRevision: target.revision,
    );
    final values = List<RosterTemplateRecord>.of(templates);
    values[index] = current.append(restored);
    return RosterTemplateCatalog(values);
  }

  RosterTemplatePromotion promote({
    required String templateId,
    required String title,
    required RosterTemplateScope scope,
    required RosterTemplateCandidate candidate,
    required String reviewedBy,
    required DateTime reviewedAt,
    required bool explicitlyApproved,
  }) {
    if (!explicitlyApproved) {
      throw StateError('A reviewer must explicitly approve template promotion.');
    }
    if (!candidate.isValid ||
        templateId.trim().isEmpty ||
        title.trim().isEmpty ||
        !scope.isValid ||
        reviewedBy.trim().isEmpty ||
        reviewedBy.trim() != candidate.reviewedBy ||
        reviewedAt.toUtc() != candidate.reviewedAt) {
      throw ArgumentError('Reviewed template evidence is incomplete.');
    }
    final scoped = visibleTo(scope);
    final duplicate = scoped.where(
      (item) =>
          item.current.semanticFingerprint == candidate.semanticFingerprint,
    );
    if (duplicate.isNotEmpty) {
      return RosterTemplatePromotion(
        status: RosterTemplatePromotionStatus.duplicate,
        template: duplicate.first,
      );
    }

    final existing = scoped.where((item) => item.id == templateId);
    final revision = RosterTemplateRevision(
      revision: existing.isEmpty ? 1 : existing.single.revisions.length + 1,
      semanticFingerprint: candidate.semanticFingerprint,
      layout: candidate.layout,
      sourceFingerprint: candidate.sourceFingerprint,
      createdBy: candidate.reviewedBy,
      createdAt: candidate.reviewedAt,
    );
    if (existing.isEmpty) {
      return RosterTemplatePromotion(
        status: RosterTemplatePromotionStatus.promoted,
        template: RosterTemplateRecord(
          id: templateId.trim(),
          title: title.trim(),
          scope: scope,
          revisions: [revision],
        ),
      );
    }
    return RosterTemplatePromotion(
      status: RosterTemplatePromotionStatus.revised,
      template: existing.single.append(revision),
    );
  }
}

String _rosterTemplateSemanticFingerprint(RosterTemplateLayout layout) =>
    sha256.convert(utf8.encode(jsonEncode(layout.toJson()))).toString();

String _normalizeLabel(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
