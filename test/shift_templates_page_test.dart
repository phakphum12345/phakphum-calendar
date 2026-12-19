import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/core/result/result.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/domain/repositories/shift_template_repository.dart';
import 'package:phakphum_calendar/features/configuration/domain/configuration_sync_metadata.dart';
import 'package:phakphum_calendar/features/configuration/infrastructure/configuration_document_api_client.dart';
import 'package:phakphum_calendar/features/shift_templates/application/shift_template_controller.dart';
import 'package:phakphum_calendar/features/shift_templates/presentation/shift_templates_page.dart';

void main() {
  const localTemplate = ShiftTemplate(
    id: 'shift:local',
    code: 'L',
    name: 'เวรที่บันทึกในเครื่อง',
    shortName: 'L',
    startTime: Duration(hours: 8),
    endTime: Duration(hours: 16),
    color: 0xff123456,
    workingHours: 8,
    rate: 500,
  );
  const remoteTemplate = ShiftTemplate(
    id: 'shift:remote',
    code: 'R',
    name: 'เวรจากเซิร์ฟเวอร์',
    shortName: 'R',
    startTime: Duration(hours: 20),
    endTime: Duration(hours: 8),
    color: 0xff654321,
    workingHours: 12,
    rate: 900,
  );

  testWidgets('migration preview cancellation never starts a migration', (
    tester,
  ) async {
    final controller = _FakeShiftTemplateController(
      migrationCandidate: const [localTemplate],
    );
    await _pumpPage(tester, controller);

    await tester.tap(find.text('ตรวจสอบและย้ายข้อมูล'));
    await tester.pumpAndSettle();

    expect(find.text('ตรวจสอบข้อมูลเวรเดิมก่อนย้าย'), findsOneWidget);
    expect(find.text('เวรที่บันทึกในเครื่อง'), findsOneWidget);
    expect(find.text('ข้อมูลเดิมจะไม่ถูกลบ และจะไม่มีการย้ายจนกว่าจะยืนยัน'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(controller.migrationCalls, 0);
    expect(controller.lastMigrationSnapshot, isNull);
  });

  testWidgets('migration requires explicit confirmation and submits the reviewed snapshot', (
    tester,
  ) async {
    final controller = _FakeShiftTemplateController(
      migrationCandidate: const [localTemplate],
    );
    await _pumpPage(tester, controller);

    await tester.tap(find.text('ตรวจสอบและย้ายข้อมูล'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยืนยันการย้าย'));
    await tester.pumpAndSettle();

    expect(controller.migrationCalls, 1);
    expect(controller.lastMigrationSnapshot, [localTemplate]);
    expect(find.text('ย้ายข้อมูลเวรสำเร็จและตรวจสอบการบันทึกกับเซิร์ฟเวอร์แล้ว'), findsOneWidget);
  });

  testWidgets('conflict banner compares both snapshots before applying use-remote choice', (
    tester,
  ) async {
    final controller = _FakeShiftTemplateController(
      templates: const [localTemplate],
      syncMetadata: _metadata(ConfigurationSyncState.conflict),
      remoteSnapshot: const [remoteTemplate],
    );
    await _pumpPage(tester, controller);

    await tester.tap(find.text('เปรียบเทียบและเลือกข้อมูล'));
    await tester.pumpAndSettle();

    expect(controller.remoteSnapshotLoads, 1);
    expect(find.text('เปรียบเทียบการตั้งค่าเวร'), findsOneWidget);
    expect(find.text('เวรที่บันทึกในเครื่อง'), findsWidgets);
    expect(find.text('เวรจากเซิร์ฟเวอร์'), findsWidgets);

    await tester.tap(find.text('ใช้ข้อมูลเซิร์ฟเวอร์'));
    await tester.pumpAndSettle();

    expect(controller.conflictResolutions, 1);
    expect(controller.lastUseRemoteChoice, isTrue);
  });

  testWidgets('revision history requires confirmation before restoring an older version', (
    tester,
  ) async {
    final controller = _FakeShiftTemplateController(
      revisions: [
        ConfigurationDocumentRevision(
          version: 2,
          schemaVersion: 1,
          payload: {'templates': [remoteTemplate.toJson()]},
          actorUserId: 'owner-2',
          createdAt: '2026-12-02T10:00:00Z',
        ),
        ConfigurationDocumentRevision(
          version: 1,
          schemaVersion: 1,
          payload: {'templates': [localTemplate.toJson()]},
          actorUserId: 'owner-1',
          createdAt: '2026-12-01T10:00:00Z',
        ),
      ],
    );
    await _pumpPage(tester, controller);

    await tester.tap(find.text('ประวัติเวอร์ชันและกู้คืน'));
    await tester.pumpAndSettle();
    expect(controller.revisionHistoryLoads, 1);
    expect(find.text('เวอร์ชัน 2 · ปัจจุบัน'), findsOneWidget);
    expect(find.textContaining('owner-1'), findsOneWidget);

    await tester.tap(find.text('เวอร์ชัน 1'));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันการกู้คืนเวอร์ชัน'), findsOneWidget);
    expect(controller.revisionRestores, 0);
    await tester.tap(find.text('ยืนยันกู้คืน'));
    await tester.pumpAndSettle();

    expect(controller.revisionRestores, 1);
    expect(controller.restoredVersion, 1);
    expect(controller.restoreWasExplicitlyApproved, isTrue);
    expect(find.textContaining('สร้าง revision ใหม่'), findsOneWidget);
  });

  testWidgets('ambiguous-write banner invokes read-only recovery action', (
    tester,
  ) async {
    final controller = _FakeShiftTemplateController(
      syncMetadata: _metadata(ConfigurationSyncState.ambiguousWrite),
    );
    await _pumpPage(tester, controller);

    expect(find.text('ผลการบันทึกยังไม่แน่ชัด ระบบจะไม่ส่งข้อมูลซ้ำเอง กรุณาตรวจสอบสถานะกับเซิร์ฟเวอร์'), findsOneWidget);
    await tester.tap(find.text('ตรวจสอบผลการบันทึก'));
    await tester.pumpAndSettle();

    expect(controller.ambiguousRecoveryCalls, 1);
    expect(find.text('ยืนยันผลการบันทึกจากข้อมูลที่อ่านกลับจากเซิร์ฟเวอร์แล้ว'), findsOneWidget);
  });
}

Future<void> _pumpPage(
  WidgetTester tester,
  _FakeShiftTemplateController controller,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ShiftTemplatesPage(controllerFactory: () => controller),
    ),
  );
  await tester.pumpAndSettle();
}

ConfigurationSyncMetadata _metadata(ConfigurationSyncState state) =>
    ConfigurationSyncMetadata(
      ownerNamespace: 'test-user',
      scopeType: 'personal',
      scopeId: 'test-user',
      configKey: 'shift.templates.v1',
      payloadFormatVersion: 1,
      remoteVersion: 2,
      state: state,
      updatedAt: DateTime.utc(2026, 12, 18),
    );

class _FakeShiftTemplateController extends ShiftTemplateController {
  _FakeShiftTemplateController({
    List<ShiftTemplate> templates = const [],
    List<ShiftTemplate> migrationCandidate = const [],
    ConfigurationSyncMetadata? syncMetadata,
    this.remoteSnapshot = const [],
    this.revisions = const [],
  }) : templateValues = templates,
       migrationCandidateValues = migrationCandidate,
       syncMetadataValue = syncMetadata,
       super(repository: _MemoryShiftTemplateRepository());

  List<ShiftTemplate> templateValues;
  final List<ShiftTemplate> migrationCandidateValues;
  final ConfigurationSyncMetadata? syncMetadataValue;
  final List<ShiftTemplate> remoteSnapshot;
  final List<ConfigurationDocumentRevision> revisions;
  int revisionHistoryLoads = 0;
  int revisionRestores = 0;
  int? restoredVersion;
  bool? restoreWasExplicitlyApproved;
  int migrationCalls = 0;
  int remoteSnapshotLoads = 0;
  int conflictResolutions = 0;
  int ambiguousRecoveryCalls = 0;
  List<ShiftTemplate>? lastMigrationSnapshot;
  bool? lastUseRemoteChoice;

  @override
  List<ShiftTemplate> get templates => templateValues;

  @override
  List<ShiftTemplate> get migrationCandidate => migrationCandidateValues;

  @override
  ConfigurationSyncMetadata? get syncMetadata => syncMetadataValue;

  @override
  List<ShiftTemplate> get remoteConflictSnapshot => remoteSnapshot;

  @override
  bool get supportsRevisionHistory => true;

  @override
  List<ConfigurationDocumentRevision> get revisionHistory => revisions;

  @override
  Future<bool> loadRevisionHistory() async {
    revisionHistoryLoads++;
    notifyListeners();
    return true;
  }

  @override
  Future<bool> restoreRevision({
    required int version,
    required bool explicitlyApproved,
  }) async {
    revisionRestores++;
    restoredVersion = version;
    restoreWasExplicitlyApproved = explicitlyApproved;
    notifyListeners();
    return true;
  }

  @override
  bool get loading => false;

  @override
  String? get error => null;

  @override
  Future<void> load() async {}

  @override
  Future<bool> migrateLocalData({
    required List<ShiftTemplate> expectedTemplates,
  }) async {
    migrationCalls++;
    lastMigrationSnapshot = List<ShiftTemplate>.of(expectedTemplates);
    return true;
  }

  @override
  Future<bool> loadRemoteConflictSnapshot() async {
    remoteSnapshotLoads++;
    notifyListeners();
    return true;
  }

  @override
  Future<bool> resolveSyncConflict({required bool useRemote}) async {
    conflictResolutions++;
    lastUseRemoteChoice = useRemote;
    templateValues = useRemote ? remoteSnapshot : templateValues;
    notifyListeners();
    return true;
  }

  @override
  Future<bool> recoverAmbiguousWrite() async {
    ambiguousRecoveryCalls++;
    notifyListeners();
    return true;
  }
}

class _MemoryShiftTemplateRepository implements ShiftTemplateRepository {
  @override
  Future<Result<void>> delete(String id) async => const Success(null);

  @override
  Future<Result<List<ShiftTemplate>>> findAll({bool activeOnly = true}) async =>
      const Success(<ShiftTemplate>[]);

  @override
  Future<Result<ShiftTemplate?>> findById(String id) async =>
      const Success(null);

  @override
  Future<Result<ShiftTemplate>> save(ShiftTemplate template) async =>
      Success(template);
}
