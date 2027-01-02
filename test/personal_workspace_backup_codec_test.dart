import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/department.dart';
import 'package:phakphum_calendar/domain/entities/employee.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/repositories/schedule_collection_reader.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/schedule/data/personal_workspace_backup_codec.dart';
import 'package:phakphum_calendar/features/schedule/data/schedule_workspace_backup_service.dart';

void main() {
  const codec = PersonalWorkspaceBackupCodec();
  final exportedAt = DateTime.utc(2026, 12, 27);

  String scheduleJson() => const ScheduleWorkspaceBackupCodec().encode(
    entries: [
      ScheduleCollectionEntry(
        id: 'schedule-1',
        revision: 'rev-1',
        isDeleted: false,
        schedule: Schedule(id: 'schedule-1', name: 'December'),
      ),
    ],
    exportedAtUtc: exportedAt,
  );

  Employee employee(String id) => Employee(
    id: id,
    employeeCode: 'E-$id',
    firstName: 'First$id',
    lastName: 'Last',
    nickname: 'Nick$id',
    department: const Department(id: 'dept-1', code: 'D1', name: 'Dept'),
    position: 'Nurse',
  );

  ShiftTemplate template(String id) => ShiftTemplate(
    id: id,
    code: 'C-$id',
    name: 'Shift $id',
    shortName: id,
    startTime: const Duration(hours: 8),
    endTime: const Duration(hours: 16),
    color: 0xFF000000,
    workingHours: 8,
  );

  String encode() => codec.encode(
    ownerNamespace: 'guest:local',
    exportedAtUtc: exportedAt,
    scheduleArtifactJson: scheduleJson(),
    employees: [employee('emp-1')],
    shiftTemplates: [template('tpl-1')],
  );

  test('round-trips schedules, employees and templates with namespace', () {
    final backup = codec.decode(encode());
    expect(backup.ownerNamespace, 'guest:local');
    expect(backup.scheduleArtifact.entries.single.id, 'schedule-1');
    expect(backup.employees.single.id, 'emp-1');
    expect(backup.shiftTemplates.single.id, 'tpl-1');
    expect(backup.fingerprint, hasLength(64));
  });

  test('rejects empty namespace and duplicate employee IDs', () {
    expect(
      () => codec.encode(
        ownerNamespace: ' ',
        exportedAtUtc: exportedAt,
        scheduleArtifactJson: scheduleJson(),
        employees: const [],
        shiftTemplates: const [],
      ),
      throwsFormatException,
    );
    expect(
      () => codec.encode(
        ownerNamespace: 'guest:local',
        exportedAtUtc: exportedAt,
        scheduleArtifactJson: scheduleJson(),
        employees: [employee('emp-1'), employee('emp-1')],
        shiftTemplates: const [],
      ),
      throwsFormatException,
    );
  });

  test('rejects non-canonical employee and template IDs', () {
    expect(
      () => codec.encode(
        ownerNamespace: 'guest:local',
        exportedAtUtc: exportedAt,
        scheduleArtifactJson: scheduleJson(),
        employees: [employee(' emp-1 ')],
        shiftTemplates: const [],
      ),
      throwsFormatException,
    );
    expect(
      () => codec.encode(
        ownerNamespace: 'guest:local',
        exportedAtUtc: exportedAt,
        scheduleArtifactJson: scheduleJson(),
        employees: const [],
        shiftTemplates: [template(' tpl-1 ')],
      ),
      throwsFormatException,
    );
  });

  test('rejects tampered section payload', () {
    final root = jsonDecode(encode()) as Map<String, Object?>;
    final sections = root['sections'] as List<Object?>;
    final first = Map<String, Object?>.from(sections.first as Map);
    first['payload'] = '{}';
    sections[0] = first;
    expect(() => codec.decode(jsonEncode(root)), throwsFormatException);
  });

  test('rejects missing section', () {
    final root = jsonDecode(encode()) as Map<String, Object?>;
    (root['sections'] as List<Object?>).removeLast();
    expect(() => codec.decode(jsonEncode(root)), throwsFormatException);
  });
}
