import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../domain/entities/employee.dart';
import '../../../domain/entities/shift_template.dart';
import '../../employees/infrastructure/employee_json_codec.dart';
import '../../shift_templates/infrastructure/shift_template_json_codec.dart';
import 'schedule_workspace_backup_service.dart';

/// Versioned personal-workspace manifest (issue #460, first slice).
///
/// Wraps the existing Schedule/tombstone workspace artifact together with
/// employee identities and personal shift templates. Every section carries
/// its own payload fingerprint; the manifest fingerprint covers the ordered
/// section descriptors. The owner namespace is explicit so a restore can
/// refuse cross-account archives. Credentials, tokens and source-file bytes
/// are never serialized. Restore application is a later slice; this codec
/// only encodes, decodes and validates.
class PersonalWorkspaceBackup {
  const PersonalWorkspaceBackup({
    required this.ownerNamespace,
    required this.exportedAtUtc,
    required this.fingerprint,
    required this.scheduleArtifact,
    required this.employees,
    required this.shiftTemplates,
  });

  final String ownerNamespace;
  final DateTime exportedAtUtc;
  final String fingerprint;
  final ScheduleWorkspaceBackupArtifact scheduleArtifact;
  final List<Employee> employees;
  final List<ShiftTemplate> shiftTemplates;
}

class PersonalWorkspaceBackupCodec {
  const PersonalWorkspaceBackupCodec({
    this.scheduleCodec = const ScheduleWorkspaceBackupCodec(),
    this.employeeCodec = const EmployeeJsonCodec(),
    this.templateCodec = const ShiftTemplateJsonCodec(),
  });

  static const format = 'shift-tools.personal-workspace-backup';
  static const version = 1;

  final ScheduleWorkspaceBackupCodec scheduleCodec;
  final EmployeeJsonCodec employeeCodec;
  final ShiftTemplateJsonCodec templateCodec;

  String encode({
    required String ownerNamespace,
    required DateTime exportedAtUtc,
    required String scheduleArtifactJson,
    required List<Employee> employees,
    required List<ShiftTemplate> shiftTemplates,
  }) {
    if (ownerNamespace.trim().isEmpty) {
      throw const FormatException('Owner namespace must not be empty.');
    }
    _requireUniqueIds(employees.map((e) => e.id), 'employee');
    _requireUniqueIds(shiftTemplates.map((t) => t.id), 'shift template');
    // Validate the embedded Schedule artifact before wrapping it.
    scheduleCodec.decode(scheduleArtifactJson);
    final sections = <Map<String, Object?>>[
      _section('schedules', scheduleArtifactJson),
      _section('employees', employeeCodec.encode(employees)),
      _section('shift_templates', templateCodec.encode(shiftTemplates)),
    ];
    return jsonEncode({
      'format': format,
      'version': version,
      'owner_namespace': ownerNamespace,
      'exported_at_utc': exportedAtUtc.toUtc().toIso8601String(),
      'sections_sha256': _fingerprint(sections),
      'sections': sections,
    });
  }

  PersonalWorkspaceBackup decode(String source) {
    final root = _object(jsonDecode(source), 'root');
    _ensureKeys(root, {
      'format',
      'version',
      'owner_namespace',
      'exported_at_utc',
      'sections_sha256',
      'sections',
    }, 'root');
    if (root['format'] != format) {
      throw const FormatException(
        'Unsupported personal workspace backup format.',
      );
    }
    if (root['version'] != version) {
      throw const FormatException(
        'Unsupported personal workspace backup version.',
      );
    }
    final ownerNamespace = _string(root, 'owner_namespace');
    if (ownerNamespace.trim().isEmpty) {
      throw const FormatException('Owner namespace must not be empty.');
    }
    final exportedAtUtc = DateTime.tryParse(_string(root, 'exported_at_utc'));
    if (exportedAtUtc == null || !exportedAtUtc.isUtc) {
      throw const FormatException('exported_at_utc must be ISO-8601 UTC.');
    }
    final rawSections = root['sections'];
    if (rawSections is! List) {
      throw const FormatException('sections must be a list.');
    }
    final payloads = <String, String>{};
    final normalized = <Map<String, Object?>>[];
    for (final raw in rawSections) {
      final section = _object(raw, 'section');
      _ensureKeys(section, {'kind', 'payload_sha256', 'payload'}, 'section');
      final kind = _string(section, 'kind');
      final payload = _string(section, 'payload');
      if (payloads.containsKey(kind)) {
        throw FormatException('Duplicate backup section: $kind.');
      }
      final digest = sha256.convert(utf8.encode(payload)).toString();
      if (section['payload_sha256'] != digest) {
        throw FormatException('Section $kind fingerprint mismatch.');
      }
      payloads[kind] = payload;
      normalized.add({
        'kind': kind,
        'payload_sha256': digest,
        'payload': payload,
      });
    }
    const required = {'schedules', 'employees', 'shift_templates'};
    if (payloads.length != required.length ||
        !payloads.keys.toSet().containsAll(required)) {
      throw const FormatException(
        'Backup must contain schedules, employees and shift_templates sections.',
      );
    }
    final fingerprint = _fingerprint(normalized);
    if (root['sections_sha256'] != fingerprint) {
      throw const FormatException('Manifest fingerprint mismatch.');
    }
    final employees = employeeCodec.decode(payloads['employees']!);
    final templates = templateCodec.decode(payloads['shift_templates']!);
    _requireUniqueIds(employees.map((e) => e.id), 'employee');
    _requireUniqueIds(templates.map((t) => t.id), 'shift template');
    return PersonalWorkspaceBackup(
      ownerNamespace: ownerNamespace,
      exportedAtUtc: exportedAtUtc,
      fingerprint: fingerprint,
      scheduleArtifact: scheduleCodec.decode(payloads['schedules']!),
      employees: List.unmodifiable(employees),
      shiftTemplates: List.unmodifiable(templates),
    );
  }

  Map<String, Object?> _section(String kind, String payload) => {
    'kind': kind,
    'payload_sha256': sha256.convert(utf8.encode(payload)).toString(),
    'payload': payload,
  };

  String _fingerprint(List<Map<String, Object?>> sections) =>
      sha256.convert(utf8.encode(jsonEncode(sections))).toString();

  void _requireUniqueIds(Iterable<String> ids, String kind) {
    final seen = <String>{};
    for (final id in ids) {
      if (id.trim().isEmpty || id != id.trim() || !seen.add(id)) {
        throw FormatException(
          'Every $kind must have a unique, canonical non-empty ID without surrounding whitespace.',
        );
      }
    }
  }

  Map<String, Object?> _object(Object? value, String path) {
    if (value is! Map) throw FormatException('$path must be a JSON object.');
    return Map<String, Object?>.from(value);
  }

  String _string(Map<String, Object?> value, String key) {
    final item = value[key];
    if (item is! String) throw FormatException('$key must be a string.');
    return item;
  }

  void _ensureKeys(
    Map<String, Object?> value,
    Set<String> expected,
    String path,
  ) {
    if (value.keys.toSet().difference(expected).isNotEmpty ||
        expected.difference(value.keys.toSet()).isNotEmpty) {
      throw FormatException('$path contains unsupported or missing fields.');
    }
  }
}
