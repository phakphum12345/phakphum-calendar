import 'package:flutter_test/flutter_test.dart';

import 'package:phakphum_calendar/features/shift_parser/application/grid_roster_workbook_scanner.dart';
import 'package:phakphum_calendar/features/shift_parser/data/roster_analysis_api_client.dart';
import 'package:phakphum_calendar/features/excel_import/domain/worksheet_info.dart';

void main() {
  group('GridRosterWorkbookScanner.scanSourceAnalysis', () {
    test('retains workbook identity, worksheet visibility and source dimensions', () {
      final analysis = RosterSourceAnalysis.fromJson({
        'schema_version': '1.0',
        'source': {
          'kind': 'workbook',
          'filename': 'roster.xlsx',
          'sha256': 'a' * 64,
          'byte_length': 128,
        },
        'workbook': {
          'date_system': '1900',
          'sheet_count': 1,
          'sheets': [
            {
              'sheet_name': 'เวรประจำเดือน',
              'sheet_state': 'hidden',
              'row_count': 8,
              'column_count': 5,
              'cells': [
                {
                  'coordinate': 'A1',
                  'row_index': 0,
                  'column_index': 0,
                  'raw_value': 'ตารางเวร',
                  'data_type': 's',
                  'number_format': 'General',
                  'is_merged': true,
                  'merged_anchor_coordinate': 'A1',
                },
                {
                  'coordinate': 'B1',
                  'row_index': 0,
                  'column_index': 1,
                  'raw_value': null,
                  'data_type': 'n',
                  'number_format': 'General',
                  'is_merged': true,
                  'merged_anchor_coordinate': 'A1',
                },
              ],
              'merged_ranges': ['A1:B1'],
              'hidden_row_indices': [6],
              'hidden_column_ranges': ['D:E'],
            },
          ],
        },
        'processing': {'role': 'source_evidence_extraction_only'},
      });

      final report = const GridRosterWorkbookScanner().scanSourceAnalysis(analysis);

      expect(report.sourceSheetCount, 1);
      expect(report.sourceFingerprint, 'sha256:${'a' * 64}');
      expect(report.sheetSummaries, hasLength(1));
      final sheet = report.sheetSummaries.single;
      expect(sheet.title, 'เวรประจำเดือน');
      expect(sheet.visibility, WorksheetVisibility.hidden);
      expect(sheet.hidden, isTrue);
      expect(sheet.hiddenRowIndexes, [6]);
      expect(sheet.hiddenColumnIndexes, [3, 4]);
    });

    test('rejects image evidence instead of interpreting it as a workbook', () {
      final analysis = RosterSourceAnalysis.fromJson({
        'schema_version': '1.0',
        'source': {'kind': 'image', 'filename': 'roster.png', 'sha256': 'b' * 64},
        'ocr': {'text': 'เวรเช้า', 'lines': [], 'tokens': []},
        'processing': {'role': 'ocr_evidence_extraction_only'},
      });

      expect(
        () => const GridRosterWorkbookScanner().scanSourceAnalysis(analysis),
        throwsArgumentError,
      );
    });
  });
}
