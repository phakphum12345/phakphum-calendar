import 'package:flutter/foundation.dart';

import '../../../core/result/result.dart';
import '../../../domain/entities/shift_template.dart';
import '../../../domain/repositories/shift_template_repository.dart';
import '../../configuration/domain/configuration_sync_metadata.dart';
import '../../configuration/infrastructure/configuration_document_api_client.dart';
import '../infrastructure/backend_shift_template_repository.dart';

/// Owns configurable shift-template state and persistence.
class ShiftTemplateController extends ChangeNotifier {
  ShiftTemplateController({required this.repository});

  final ShiftTemplateRepository repository;
  List<ShiftTemplate> _templates = const [];
  bool _loading = false;
  String? _error;
  List<ShiftTemplate> _migrationCandidate = const [];
  ConfigurationSyncMetadata? _syncMetadata;
  List<ShiftTemplate> _remoteConflictSnapshot = const [];
  List<ConfigurationDocumentRevision> _revisionHistory = const [];

  List<ShiftTemplate> get templates => _templates;

  bool get loading => _loading;

  String? get error => _error;

  List<ShiftTemplate> get migrationCandidate => _migrationCandidate;

  ConfigurationSyncMetadata? get syncMetadata => _syncMetadata;

  List<ShiftTemplate> get remoteConflictSnapshot => _remoteConflictSnapshot;

  List<ConfigurationDocumentRevision> get revisionHistory => _revisionHistory;

  bool get supportsRevisionHistory {
    final backend = repository;
    return backend is BackendShiftTemplateRepository &&
        backend.api.isConfigured;
  }

  /// Loads templates and creates the standard editable defaults once.
  Future<void> load() async {
    if (_loading) return;
    _setLoading();
    final result = await repository.findAll(activeOnly: false);
    switch (result) {
      case Success<List<ShiftTemplate>>(value: final templates):
        if (templates.isEmpty && repository is! BackendShiftTemplateRepository) {
          await _seedDefaults();
        } else {
          _templates = _ordered(templates);
        }
      case Failure<List<ShiftTemplate>>():
        _error = result.message;
    }
    final currentRepository = repository;
    if (currentRepository is BackendShiftTemplateRepository) {
      final candidate = await currentRepository.loadMigrationCandidate();
      switch (candidate) {
        case Success<List<ShiftTemplate>>(value: final values):
          _migrationCandidate = _ordered(values);
        case Failure<List<ShiftTemplate>>():
          _error = candidate.message;
      }
      _syncMetadata = await currentRepository.loadSyncMetadata();
    } else {
      _syncMetadata = null;
    }
    _loading = false;
    notifyListeners();
  }

  /// Migrates the reviewed local snapshot only after the user explicitly approves.
  Future<bool> migrateLocalData({
    required List<ShiftTemplate> expectedTemplates,
  }) async {
    final backend = repository;
    if (backend is! BackendShiftTemplateRepository) return false;
    _setLoading();
    final result = await backend.migrateLocalData(
      explicitlyApproved: true,
      expectedTemplates: expectedTemplates,
    );
    switch (result) {
      case Success<void>():
        _migrationCandidate = const [];
        _loading = false;
        notifyListeners();
        await load();
        return true;
      case Failure<void>():
        _error = result.message;
        _loading = false;
        notifyListeners();
        return false;
    }
  }

  /// Loads the current server snapshot for a user-reviewed comparison.
  Future<bool> loadRemoteConflictSnapshot() async {
    final backend = repository;
    if (backend is! BackendShiftTemplateRepository) return false;
    _setLoading();
    final result = await backend.loadRemoteSnapshot();
    switch (result) {
      case Success<List<ShiftTemplate>>(value: final values):
        _remoteConflictSnapshot = _ordered(values);
        _loading = false;
        notifyListeners();
        return true;
      case Failure<List<ShiftTemplate>>():
        _error = result.message;
        _loading = false;
        notifyListeners();
        return false;
    }
  }

  /// Applies the explicit use-remote / keep-local decision.
  Future<bool> resolveSyncConflict({required bool useRemote}) async {
    final backend = repository;
    if (backend is! BackendShiftTemplateRepository) return false;
    _setLoading();
    final result = await backend.resolveConflict(useRemote: useRemote);
    switch (result) {
      case Success<void>():
        _remoteConflictSnapshot = const [];
        _loading = false;
        notifyListeners();
        await load();
        return true;
      case Failure<void>():
        _error = result.message;
        _syncMetadata = await backend.loadSyncMetadata();
        _loading = false;
        notifyListeners();
        return false;
    }
  }

  /// Reconciles an ambiguous write using a read only; no retry is attempted.
  Future<bool> recoverAmbiguousWrite() async {
    final backend = repository;
    if (backend is! BackendShiftTemplateRepository) return false;
    _setLoading();
    final result = await backend.recoverAmbiguousWrite();
    switch (result) {
      case Success<void>():
        _remoteConflictSnapshot = const [];
        _loading = false;
        notifyListeners();
        await load();
        return true;
      case Failure<void>():
        _error = result.message;
        _syncMetadata = await backend.loadSyncMetadata();
        _loading = false;
        notifyListeners();
        return false;
    }
  }

  /// Loads immutable server revisions for inspection before a restore decision.
  Future<bool> loadRevisionHistory() async {
    final backend = repository;
    if (backend is! BackendShiftTemplateRepository) return false;
    _setLoading();
    final result = await backend.loadRevisionHistory();
    switch (result) {
      case Success<List<ConfigurationDocumentRevision>>(value: final values):
        _revisionHistory = List.unmodifiable(values);
        _loading = false;
        notifyListeners();
        return true;
      case Failure<List<ConfigurationDocumentRevision>>():
        _error = result.message;
        _loading = false;
        notifyListeners();
        return false;
    }
  }

  /// Restores a selected revision only after the page presents confirmation.
  Future<bool> restoreRevision({
    required int version,
    required bool explicitlyApproved,
  }) async {
    final backend = repository;
    if (backend is! BackendShiftTemplateRepository) return false;
    _setLoading();
    final result = await backend.restoreRevision(
      version: version,
      explicitlyApproved: explicitlyApproved,
    );
    switch (result) {
      case Success<void>():
        _revisionHistory = const [];
        _loading = false;
        notifyListeners();
        await load();
        await loadRevisionHistory();
        return true;
      case Failure<void>():
        _error = result.message;
        _syncMetadata = await backend.loadSyncMetadata();
        _loading = false;
        notifyListeners();
        return false;
    }
  }

  /// Creates or updates one template.
  Future<bool> save(ShiftTemplate template) async {
    _setLoading();
    final result = await repository.save(template);
    switch (result) {
      case Success<ShiftTemplate>():
        final values = List<ShiftTemplate>.of(_templates);
        final index = values.indexWhere((item) => item.id == template.id);
        if (index == -1) {
          values.add(template);
        } else {
          values[index] = template;
        }
        _templates = _ordered(values);
      case Failure<ShiftTemplate>():
        _error = result.message;
    }
    final currentRepository = repository;
    if (currentRepository is BackendShiftTemplateRepository) {
      _syncMetadata = await currentRepository.loadSyncMetadata();
    }
    _loading = false;
    notifyListeners();
    return result.isSuccess;
  }

  /// Deactivates a template while preserving existing assignment references.
  Future<bool> deactivate(ShiftTemplate template) {
    return save(template.copyWith(active: false));
  }

  void _setLoading() {
    _loading = true;
    _error = null;
    notifyListeners();
  }

  Future<void> _seedDefaults() async {
    final saved = <ShiftTemplate>[];
    for (final template in defaultShiftTemplates) {
      final result = await repository.save(template);
      switch (result) {
        case Success<ShiftTemplate>(value: final value):
          saved.add(value);
        case Failure<ShiftTemplate>():
          _error = result.message;
          _templates = _ordered(saved);
          return;
      }
    }
    _templates = _ordered(saved);
  }

  List<ShiftTemplate> _ordered(Iterable<ShiftTemplate> values) {
    final result = values.toList()
      ..sort((left, right) {
        final order = left.sortOrder.compareTo(right.sortOrder);
        return order != 0 ? order : left.id.compareTo(right.id);
      });
    return List.unmodifiable(result);
  }
}

/// Editable initial catalog supplied only when no templates are persisted.
const defaultShiftTemplates = [
  ShiftTemplate(
    id: 'shift:morning',
    code: 'ช',
    name: 'เวรเช้า',
    shortName: 'ช',
    startTime: Duration(hours: 6),
    endTime: Duration(hours: 14),
    workingHours: 8,
    color: 0xFF039BE5,
    sortOrder: 0,
  ),
  ShiftTemplate(
    // Keep the historical ID so existing references remain recognizable.
    // This default is seeded only when no templates exist; saved user settings
    // are never overwritten by the default catalog.
    id: 'shift:day',
    code: 'พัก',
    name: 'ช่วงพักกลางวัน',
    shortName: 'พัก',
    description: 'ค่าเริ่มต้นเป็นช่วงพัก ไม่ใช่เวรทำงาน; ปรับเวลาและเปลี่ยนเป็นงานแทนได้ตามสถานที่',
    startTime: Duration(hours: 12),
    endTime: Duration(hours: 13),
    workingHours: 0,
    color: 0xFF00897B,
    sortOrder: 1,
  ),
  ShiftTemplate(
    id: 'shift:evening',
    code: 'บ',
    name: 'เวรบ่าย',
    shortName: 'บ',
    startTime: Duration(hours: 16),
    endTime: Duration(hours: 24),
    workingHours: 8,
    color: 0xFFF6BF26,
    sortOrder: 2,
  ),
  ShiftTemplate(
    id: 'shift:night',
    code: 'ด',
    name: 'เวรดึก',
    shortName: 'ด',
    startTime: Duration.zero,
    endTime: Duration(hours: 8),
    workingHours: 8,
    color: 0xFF7986CB,
    sortOrder: 3,
  ),
];
