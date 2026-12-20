import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/domain/entities/schedule.dart';
import 'package:phakphum_calendar/features/schedule/data/shared_preferences_schedule_repository.dart';
import 'package:phakphum_calendar/features/shift_parser/data/grid_roster_bundle_journal.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/grid_roster_import_provenance.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/excel_import/domain/xlsx_embedded_media_asset.dart';

class _MemoryStore implements ScheduleKeyValueStore, ScheduleKeyEnumerator {
  final values = <String, String>{};
  bool failCommittedWrite = false;

  @override
  Future<Set<String>> getKeys() async => values.keys.toSet();

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    if (failCommittedWrite && value.contains('"state":"committed"')) {
      failCommittedWrite = false;
      throw StateError('simulated interruption before committed write');
    }
    values[key] = value;
  }
}

GridRosterImportProvenance _provenance({
  required String runId,
  required GridRosterImportLifecycle lifecycle,
  String revision = 'revision-1',
  String scheduleId = 'schedule-1',
  GridRosterOcrLayoutReview? ocrLayoutReview,
  List<RosterSourceObservation> sourceObservations = const [],
  List<GridRosterProvenanceRegionCandidate> regionCandidates = const [],
  List<XlsxEmbeddedMediaEvidence> embeddedMediaEvidence = const [],
  List<GridRosterProvenanceSection> sections = const [],
  List<GridRosterAssignmentProvenance> assignments = const [],
  bool contextIsolationEnabled = false,
}) {
  return GridRosterImportProvenance(
    importRunId: runId,
    sourceFingerprint: 'sha256:source-$runId',
    parserVersion: 'grid-parser/1',
    createdAtUtc: DateTime.utc(2026, 11, 24, 10),
    targetScheduleId: scheduleId,
    targetScheduleRevision: revision,
    lifecycle: lifecycle,
    contextIsolationEnabled: contextIsolationEnabled,
    ocrLayoutReview: ocrLayoutReview,
    sourceObservations: sourceObservations,
    regionCandidates: regionCandidates,
    embeddedMediaEvidence: embeddedMediaEvidence,
    acceptedScheduleFingerprint:
        lifecycle == GridRosterImportLifecycle.committed
            ? 'sha256:accepted-$runId'
            : null,
    sections: sections,
    assignments: assignments,
    diagnostics: const [],
  );
}

void main() {
  late _MemoryStore store;
  late GridRosterBundleJournal journal;
  final schedule = Schedule(id: 'schedule-1', name: 'November roster');

  setUp(() {
    store = _MemoryStore();
    journal = GridRosterBundleJournal(store: store);
  });

  test('commits and recovers Schedule with matching provenance', () async {
    final saved = await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.prepared,
      ),
      committedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.committed,
      ),
      currentTargetRevision: 'revision-1',
    );

    final recovered = await journal.recover('schedule-1');

    expect(saved.generation, 1);
    expect(recovered?.generation, 1);
    expect(recovered?.schedule.id, schedule.id);
    expect(recovered?.provenance.importRunId, 'run-1');
    expect(
      recovered?.provenance.lifecycle,
      GridRosterImportLifecycle.committed,
    );
  });

  test('commits and reads back source-scoped context through a fresh journal', () async {
    const sourceFingerprint = 'sha256:source-context-run';
    final context = GridRosterProvenanceSectionContext(
      contextId: 'context-section-1',
      sourceRevisionFingerprint: sourceFingerprint,
      sourceRegionIdentity: jsonEncode([
        'book-1', 1, 'Sheet A', null, null, 'region-0', 0, 10, 0, 5,
      ]),
      dateScopeStart: DateTime.utc(2026, 11, 1),
      dateScopeEnd: DateTime.utc(2026, 11, 30),
      employeeIds: const ['employee-1'],
      shiftTemplateIds: const ['template-day'],
      calendarSystem: 'gregorian',
      timeZone: 'Asia/Bangkok',
      shiftRuleFingerprint: 'sha256:rules-1',
    );
    final section = GridRosterProvenanceSection(
      sectionId: 'section-1',
      title: 'November',
      readinessCode: 'ready',
      startDate: DateTime.utc(2026, 11, 1),
      endDate: DateTime.utc(2026, 11, 30),
      reasonCodes: const [],
      sourceSpreadsheetId: 'book-1',
      sourceSheetId: 1,
      sourceSheetTitle: 'Sheet A',
      sourceRegionId: 'region-0',
      sourceRegionStartRow: 0,
      sourceRegionEndRow: 10,
      sourceRegionStartColumn: 0,
      sourceRegionEndColumn: 5,
      contextSnapshot: context,
    );
    final regionCandidate = GridRosterProvenanceRegionCandidate(
      regionId: 'region-0',
      sheetId: 1,
      sheetTitle: 'Sheet A',
      startRow: 0,
      endRow: 10,
      startColumn: 0,
      endColumn: 5,
      evidence: const ['reviewer_confirmed_region'],
    );
    final assignment = GridRosterAssignmentProvenance(
      sourceAssignmentId: 'section-1:A1',
      sectionId: 'section-1',
      assignmentDate: DateTime.utc(2026, 11, 1),
      canonicalEmployeeId: 'employee-1',
      shiftTemplateId: 'template-day',
      shiftRuleKind: GridRosterShiftRuleKind.configuredTemplate,
      reviewDecision: GridRosterReviewDecision.include,
      reviewerId: 'reviewer-1',
      reviewedAtUtc: DateTime.utc(2026, 11, 1, 10),
    );
    final prepared = _provenance(
      runId: 'context-run',
      lifecycle: GridRosterImportLifecycle.prepared,
      sections: [section],
      assignments: [assignment],
      regionCandidates: [regionCandidate],
      contextIsolationEnabled: true,
    );
    final committed = _provenance(
      runId: 'context-run',
      lifecycle: GridRosterImportLifecycle.committed,
      sections: [section],
      assignments: [assignment],
      regionCandidates: [regionCandidate],
      contextIsolationEnabled: true,
    );

    await journal.commit(
      schedule: schedule,
      preparedProvenance: prepared,
      committedProvenance: committed,
      currentTargetRevision: 'revision-1',
    );

    final recovered = await GridRosterBundleJournal(store: store)
        .recover('schedule-1');
    expect(recovered, isNotNull);
    expect(recovered!.provenance.contextIsolationEnabled, isTrue);
    final recoveredContext = recovered.provenance.sections.single.contextSnapshot!;
    expect(recoveredContext.sourceRevisionFingerprint, sourceFingerprint);
    expect(
      recoveredContext.sourceRegionIdentity,
      jsonEncode(['book-1', 1, 'Sheet A', null, null, 'region-0', 0, 10, 0, 5]),
    );
    expect(recoveredContext.dateScopeStart, DateTime.utc(2026, 11, 1));
    expect(recoveredContext.dateScopeEnd, DateTime.utc(2026, 11, 30));
    expect(recoveredContext.employeeIds, ['employee-1']);
    expect(recoveredContext.shiftTemplateIds, ['template-day']);
    expect(recovered.provenance.assignments.single.canonicalEmployeeId, 'employee-1');
  });

  test('rejects a persisted section context from a neighboring source region', () {
    const runId = 'mismatched-region';
    final section = GridRosterProvenanceSection(
      sectionId: 'section-region-a',
      title: 'Region A',
      readinessCode: 'ready',
      startDate: DateTime.utc(2026, 11, 1),
      endDate: DateTime.utc(2026, 11, 30),
      reasonCodes: const [],
      sourceSpreadsheetId: 'book-1',
      sourceSheetId: 7,
      sourceSheetTitle: 'Sheet A',
      sourceRegionId: 'region-a',
      sourceRegionStartRow: 0,
      sourceRegionEndRow: 4,
      sourceRegionStartColumn: 0,
      sourceRegionEndColumn: 4,
      contextSnapshot: GridRosterProvenanceSectionContext(
        contextId: 'context-region-b',
        sourceRevisionFingerprint: 'sha256:source-$runId',
        sourceRegionIdentity: jsonEncode([
          'book-1', 7, 'Sheet A', null, null, 'region-b', 0, 4, 6, 10,
        ]),
        dateScopeStart: DateTime.utc(2026, 11, 1),
        dateScopeEnd: DateTime.utc(2026, 11, 30),
        employeeIds: const ['employee-1'],
        shiftTemplateIds: const ['template-day'],
        calendarSystem: 'gregorian',
        timeZone: 'Asia/Bangkok',
        shiftRuleFingerprint: 'sha256:rules-region-b',
      ),
    );

    expect(
      () => _provenance(
        runId: runId,
        lifecycle: GridRosterImportLifecycle.prepared,
        sections: [section],
        regionCandidates: [
          GridRosterProvenanceRegionCandidate(
            regionId: 'region-a',
            sheetId: 7,
            sheetTitle: 'Sheet A',
            startRow: 0,
            endRow: 4,
            startColumn: 0,
            endColumn: 4,
            evidence: const ['reviewer_confirmed_region'],
          ),
        ],
        contextIsolationEnabled: true,
      ),
      throwsArgumentError,
    );
  });

  test('commits and recovers discovered region candidate evidence', () async {
    final candidate = GridRosterProvenanceRegionCandidate(
      regionId: 'sheet-10:r0-2:c0-7',
      sheetId: 10,
      sheetTitle: 'X-OPD',
      startRow: 0,
      endRow: 2,
      startColumn: 0,
      endColumn: 7,
      blankColumnGaps: const [3],
      evidence: const ['blank_column_boundary_evidence'],
    );
    await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'region-run',
        lifecycle: GridRosterImportLifecycle.prepared,
        regionCandidates: [candidate],
      ),
      committedProvenance: _provenance(
        runId: 'region-run',
        lifecycle: GridRosterImportLifecycle.committed,
        regionCandidates: [candidate],
      ),
      currentTargetRevision: 'revision-1',
    );

    final recovered = await journal.recover('schedule-1');
    expect(recovered?.provenance.regionCandidates, hasLength(1));
    expect(
      recovered?.provenance.regionCandidates.single.regionId,
      'sheet-10:r0-2:c0-7',
    );
    expect(recovered?.provenance.regionCandidates.single.blankColumnGaps, [3]);
  });

  test('commits and reads back embedded XLSX media hashes and anchor lineage', () async {
    const coordinateSpace = 'xlsx_embedded_image_normalized_top_left';
    final media = XlsxEmbeddedMediaEvidence(
      workbookFingerprint: 'sha256:source-media-run',
      mediaPartName: 'xl/media/embedded.png',
      sha256: 'sha256:media-payload',
      mimeType: 'image/png',
      width: 64,
      height: 32,
      sources: const [
        XlsxEmbeddedMediaSource(
          worksheetName: 'Night',
          drawingPartName: 'xl/drawings/drawing3.xml',
          anchorType: 'oneCellAnchor',
          relationshipId: 'rIdMedia3',
          fromRowIndex: 7,
          fromColumnIndex: 5,
        ),
      ],
      ocrObservationIds: const ['journal-media-ocr-1'],
      coordinateSpace: coordinateSpace,
    );
    final sourceObservations = [
      RosterSourceObservation(
        id: 'journal-media-ocr-1',
        text: 'P2',
        bounds: RosterSourceBounds(
          left: 0.2,
          top: 0.1,
          right: 0.4,
          bottom: 0.2,
        ),
        sourceAssetId: media.sourceIdentityFor(media.sources.single),
        coordinateSpace: coordinateSpace,
      ),
    ];
    await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'media-run',
        lifecycle: GridRosterImportLifecycle.prepared,
        embeddedMediaEvidence: [media],
        sourceObservations: sourceObservations,
      ),
      committedProvenance: _provenance(
        runId: 'media-run',
        lifecycle: GridRosterImportLifecycle.committed,
        embeddedMediaEvidence: [media],
        sourceObservations: sourceObservations,
      ),
      currentTargetRevision: 'revision-1',
    );

    final recovered = await journal.recover('schedule-1');
    final restored = recovered!.provenance.embeddedMediaEvidence.single;

    expect(restored.mediaPartName, 'xl/media/embedded.png');
    expect(restored.sha256, 'sha256:media-payload');
    expect(restored.sources.single.relationshipId, 'rIdMedia3');
    expect(restored.sources.single.fromRowIndex, 7);
    expect(restored.sources.single.fromColumnIndex, 5);
    expect(restored.ocrObservationIds, ['journal-media-ocr-1']);
    expect(restored.coordinateSpace, coordinateSpace);
    expect(
      recovered.provenance.sourceObservations.single.text,
      '[redacted]',
    );
    expect(
      recovered.provenance.sourceObservations.single.coordinateSpace,
      coordinateSpace,
    );
  });

  test('commits and recovers reviewer-confirmed OCR layout evidence', () async {
    final observations = [
      RosterSourceObservation(
        id: 'ocr-journal-1',
        text: 'Date',
        bounds: RosterSourceBounds(left: 0.1, top: 0.1, right: 0.3, bottom: 0.2),
      ),
    ];
    final mapping = GridRosterOcrLayoutReview(
      sourceFingerprint: 'sha256:source-layout-run',
      coordinateSpace: observations.single.coordinateSpace,
      orientation: GridRosterOcrLayoutOrientation.datesAcrossColumns,
      dateHeaderIndex: 0,
      employeeHeaderIndex: 0,
      reviewerId: 'reviewer-journal',
      reviewedAtUtc: DateTime.utc(2026, 12, 7, 13),
      sourceObservationIds: const ['ocr-journal-1'],
    );

    await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'layout-run',
        lifecycle: GridRosterImportLifecycle.prepared,
        ocrLayoutReview: mapping,
        sourceObservations: observations,
      ),
      committedProvenance: _provenance(
        runId: 'layout-run',
        lifecycle: GridRosterImportLifecycle.committed,
        ocrLayoutReview: mapping,
        sourceObservations: observations,
      ),
      currentTargetRevision: 'revision-1',
    );

    final recovered = await GridRosterBundleJournal(store: store).recover(
      'schedule-1',
    );
    expect(recovered?.provenance.ocrLayoutReview, isNotNull);
    expect(
      recovered?.provenance.ocrLayoutReview?.reviewerId,
      'reviewer-journal',
    );
    expect(
      recovered?.provenance.ocrLayoutReview?.sourceObservationIds,
      ['ocr-journal-1'],
    );
  });

  test('stale target revision is rejected before any journal write', () async {
    await expectLater(
      journal.commit(
        schedule: schedule,
        preparedProvenance: _provenance(
          runId: 'stale',
          lifecycle: GridRosterImportLifecycle.prepared,
        ),
        committedProvenance: _provenance(
          runId: 'stale',
          lifecycle: GridRosterImportLifecycle.committed,
        ),
        currentTargetRevision: 'revision-old',
      ),
      throwsA(isA<GridRosterBundleJournalException>()),
    );
    expect(store.values, isEmpty);
  });

  test('same committed run is idempotent', () async {
    final first = await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.prepared,
      ),
      committedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.committed,
      ),
      currentTargetRevision: 'revision-1',
    );
    final second = await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.prepared,
      ),
      committedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.committed,
      ),
      currentTargetRevision: 'revision-1',
    );

    expect(second.generation, first.generation);
    expect(store.values.length, 1);
  });

  test('interrupted next generation leaves previous committed bundle recoverable',
      () async {
    await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.prepared,
      ),
      committedProvenance: _provenance(
        runId: 'run-1',
        lifecycle: GridRosterImportLifecycle.committed,
      ),
      currentTargetRevision: 'revision-1',
    );

    store.failCommittedWrite = true;
    await expectLater(
      journal.commit(
        schedule: schedule,
        preparedProvenance: _provenance(
          runId: 'run-2',
          lifecycle: GridRosterImportLifecycle.prepared,
        ),
        committedProvenance: _provenance(
          runId: 'run-2',
          lifecycle: GridRosterImportLifecycle.committed,
        ),
        currentTargetRevision: 'revision-1',
      ),
      throwsA(isA<StateError>()),
    );

    final recovered = await journal.recover('schedule-1');
    expect(recovered?.generation, 1);
    expect(recovered?.provenance.importRunId, 'run-1');
  });

  test('discovers Schedule IDs only from valid journal namespace records', () async {
    final secondSchedule = Schedule(
      id: 'schedule-2',
      name: 'December roster',
    );
    for (final entry in [
      (schedule, 'run-1'),
      (secondSchedule, 'run-2'),
    ]) {
      await journal.commit(
        schedule: entry.$1,
        preparedProvenance: _provenance(
          runId: entry.$2,
          lifecycle: GridRosterImportLifecycle.prepared,
          scheduleId: entry.$1.id,
        ),
        committedProvenance: _provenance(
          runId: entry.$2,
          lifecycle: GridRosterImportLifecycle.committed,
          scheduleId: entry.$1.id,
        ),
        currentTargetRevision: 'revision-1',
      );
    }
    store.values['unrelated.application.preference'] = 'ignored';

    final discovered = await journal.discoverScheduleIds();

    expect(discovered, ['schedule-1', 'schedule-2']);
  });

  test('a new journal instance discovers and recovers committed data after restart', () async {
    await journal.commit(
      schedule: schedule,
      preparedProvenance: _provenance(
        runId: 'restart-run',
        lifecycle: GridRosterImportLifecycle.prepared,
      ),
      committedProvenance: _provenance(
        runId: 'restart-run',
        lifecycle: GridRosterImportLifecycle.committed,
      ),
      currentTargetRevision: 'revision-1',
    );

    // A fresh journal object must recover only from its durable store.
    final restartedJournal = GridRosterBundleJournal(store: store);
    expect(await restartedJournal.discoverScheduleIds(), ['schedule-1']);
    final recovered = await restartedJournal.recover('schedule-1');

    expect(recovered?.provenance.importRunId, 'restart-run');
    expect(recovered?.provenance.lifecycle, GridRosterImportLifecycle.committed);
    expect(recovered?.schedule.id, schedule.id);
  });

  test('prepared-only record is never returned as committed', () async {
    store.failCommittedWrite = true;
    await expectLater(
      journal.commit(
        schedule: schedule,
        preparedProvenance: _provenance(
          runId: 'run-1',
          lifecycle: GridRosterImportLifecycle.prepared,
        ),
        committedProvenance: _provenance(
          runId: 'run-1',
          lifecycle: GridRosterImportLifecycle.committed,
        ),
        currentTargetRevision: 'revision-1',
      ),
      throwsA(isA<StateError>()),
    );

    expect(await journal.recover('schedule-1'), isNull);
  });
}
