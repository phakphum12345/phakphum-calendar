import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/models/shift.dart';
import 'package:phakphum_calendar/domain/entities/shift_template.dart';
import 'package:phakphum_calendar/services/roster_revision_service.dart';
import 'package:phakphum_calendar/services/roster_timeline_generator.dart';

const _timelineTemplates = [
  ShiftTemplate(
    id: 'timeline-p1',
    code: 'UP1',
    name: 'P1 เช้า',
    shortName: 'P1 เช้า',
    startTime: Duration(hours: 8),
    endTime: Duration(hours: 16),
    color: 0xff123456,
    workingHours: 8,
  ),
  ShiftTemplate(
    id: 'timeline-p2',
    code: 'UP2',
    name: 'P2 เช้า',
    shortName: 'P2 เช้า',
    startTime: Duration(hours: 8),
    endTime: Duration(hours: 16),
    color: 0xff123456,
    workingHours: 8,
  ),
  ShiftTemplate(
    id: 'timeline-gen',
    code: 'GEN',
    name: 'GEN',
    shortName: 'GEN',
    startTime: Duration(hours: 8),
    endTime: Duration(hours: 16),
    color: 0xff123456,
    workingHours: 8,
  ),
  ShiftTemplate(
    id: 'timeline-gen-pm',
    code: 'GEN_PM',
    name: 'GEN บ่าย',
    shortName: 'GEN บ่าย',
    startTime: Duration(hours: 16),
    endTime: Duration(hours: 24),
    color: 0xff123456,
    workingHours: 8,
  ),
];

void main() {
  test('builds revision timelines from every sheet and repeated date-first blocks', () {
    final first = RosterRevisionDocument(
      revisionId: 'revision-1',
      modifiedAt: DateTime.utc(2026, 11, 1),
      snapshots: [
        SheetSnapshot(
          title: 'ตารางหลัก',
          rows: [
            ['เวรหลัก ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
            ['วันที่', 1, 2, 3, 4, 5, 6, 7],
            ['P1 เช้า', 'Alice', 'Alice', 'Alice', 'Alice', 'Alice', 'Alice', 'Alice'],
            [],
            ['MRI ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
            ['วันที่', 1, 2, 3, 4, 5, 6, 7],
            ['P2 เช้า', 'Carol', 'Carol', 'Carol', 'Carol', 'Carol', 'Carol', 'Carol'],
          ],
        ),
        SheetSnapshot(
          title: 'คลินิกพิเศษ',
          hidden: true,
          rows: [
            ['GEN ประจำเดือน ธันวาคม พ.ศ. 2569'],
            ['วันที่', 1, 2, 3, 4, 5, 6, 7],
            ['GEN', 'Eve', 'Eve', 'Eve', 'Eve', 'Eve', 'Eve', 'Eve'],
            ['GEN บ่าย', 'Eve บ่าย', 'Eve บ่าย', 'Eve บ่าย', 'Eve บ่าย', 'Eve บ่าย', 'Eve บ่าย', 'Eve บ่าย'],
          ],
        ),
      ],
    );
    final second = RosterRevisionDocument(
      revisionId: 'revision-2',
      modifiedAt: DateTime.utc(2026, 11, 2),
      snapshots: [
        SheetSnapshot(
          title: 'ตารางหลัก',
          rows: [
            ['เวรหลัก ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
            ['วันที่', 1, 2, 3, 4, 5, 6, 7],
            ['P1 เช้า', 'Bob', 'Bob', 'Bob', 'Bob', 'Bob', 'Bob', 'Bob'],
            [],
            ['MRI ประจำเดือน พฤศจิกายน พ.ศ. 2569'],
            ['วันที่', 1, 2, 3, 4, 5, 6, 7],
            ['P2 เช้า', 'Dana', 'Dana', 'Dana', 'Dana', 'Dana', 'Dana', 'Dana'],
          ],
        ),
        SheetSnapshot(
          title: 'คลินิกพิเศษ',
          hidden: true,
          rows: [
            ['GEN ประจำเดือน ธันวาคม พ.ศ. 2569'],
            ['วันที่', 1, 2, 3, 4, 5, 6, 7],
            ['GEN', 'Frank', 'Frank', 'Frank', 'Frank', 'Frank', 'Frank', 'Frank'],
            ['GEN บ่าย', 'Frank บ่าย', 'Frank บ่าย', 'Frank บ่าย', 'Frank บ่าย', 'Frank บ่าย', 'Frank บ่าย', 'Frank บ่าย'],
          ],
        ),
      ],
    );

    final result = const RosterTimelineGenerator(
      shiftTemplates: _timelineTemplates,
    ).generateFromDocumentsWithDiagnostics([first, second]);

    expect(result.timelines, hasLength(28));
    final workerChains = result.timelines.values
        .map((timeline) => timeline.workerChain.join(' → '))
        .toSet();
    expect(workerChains, {
      'Alice → Bob',
      'Carol → Dana',
      'Eve → Frank',
      'Eve บ่าย → Frank บ่าย',
    });
    expect(result.warnings, isEmpty);
  });

  test('does not build history from a malformed date block', () async {
    final days = [
      ...List<int>.generate(16, (index) => index + 1),
      30,
      ...List<int>.generate(13, (index) => index + 18),
    ];
    final revision = RosterRevisionDocument(
      revisionId: 'revision-malformed',
      modifiedAt: DateTime.utc(2026, 11, 3),
      snapshots: [
        SheetSnapshot(
          title: 'X-OPD',
          rows: [
            ['X-OPD 1 พฤศจิกายน 2569 - 30 พฤศจิกายน 2569'],
            ['วันที่', ...days],
            ['X-OPD', ...List<String>.filled(days.length, 'Alice')],
          ],
        ),
      ],
    );

    final result = const RosterTimelineGenerator()
        .generateFromDocumentsWithDiagnostics([revision]);

    expect(result.timelines, isEmpty);
    expect(result.warnings, isNotEmpty);
    expect(
      result.warnings.join(' '),
      contains('30'),
    );

    final asyncResult = await const RosterTimelineGenerator()
        .generateFromDocumentsWithDiagnosticsAsync([revision]);
    expect(asyncResult.timelines, result.timelines);
    expect(asyncResult.warnings, result.warnings);
  });

  test('does not expose a Google Sheets link for synthetic revision metadata', () {
    final shift = Shift(
      code: 'UP1',
      rowLabel: 'P1 เช้า',
      assignedName: 'Alice',
      start: DateTime(2026, 11, 1, 8),
      end: DateTime(2026, 11, 1, 16),
      sheetTitle: 'Historical export',
      cell: 'B3',
      category: ShiftCategory.own,
      sourceSpreadsheetId: '',
      sourceSheetId: 0,
    );

    expect(shift.sourceUrl, isNull);
  });
  test(
    'yields to the browser event loop between historical revisions',
    () async {
      final documents = [
        for (var index = 0; index < 4; index++)
          RosterRevisionDocument(
            revisionId: 'browser-revision-$index',
            modifiedAt: DateTime.utc(2026, 11, 1).add(Duration(days: index)),
            snapshots: const [],
          ),
      ];
      var eventLoopYielded = false;
      final generation = const RosterTimelineGenerator()
          .generateFromDocumentsWithDiagnosticsAsync(documents);
      Future<void>.delayed(Duration.zero).then((_) {
        eventLoopYielded = true;
      });

      final result = await generation;

      expect(result.timelines, isEmpty);
      expect(result.warnings, hasLength(4));
      expect(eventLoopYielded, isTrue);
    },
    // Native platforms use compute() in a worker isolate; only Web needs the
    // cooperative event-loop yield asserted by this browser-specific test.
    skip: !kIsWeb,
  );
}
