import 'package:flutter_test/flutter_test.dart';

import 'package:phakphum_calendar/features/shift_parser/data/roster_analysis_api_client.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_analysis_workbook_adapter.dart';
import 'package:phakphum_calendar/features/excel_import/domain/worksheet_info.dart';

void main() {
  group('RosterSourceAnalysis', () {
    test('retains workbook source coordinates, merge anchors and hidden metadata', () {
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

      expect(analysis.isWorkbook, isTrue);
      expect(analysis.source['sha256'], 'a' * 64);
      final sheets = analysis.evidence['sheets'] as List;
      final sheet = sheets.single as Map;
      expect(sheet['sheet_state'], 'hidden');
      expect(sheet['hidden_row_indices'], [6]);
      expect(sheet['hidden_column_ranges'], ['D:E']);
      final cells = sheet['cells'] as List;
      expect((cells.first as Map)['coordinate'], 'A1');
      expect((cells.first as Map)['is_merged'], isTrue);
      expect((cells.last as Map)['merged_anchor_coordinate'], 'A1');

      final report = const RosterAnalysisWorkbookAdapter().parse(analysis);
      expect(report.sourceSheetCount, 1);
      expect(report.sourceFingerprint, 'sha256:' + ('a' * 64));
      expect(report.sheetSummaries.single.visibility, WorksheetVisibility.hidden);
      expect(report.sheetSummaries.single.hiddenRowIndexes, [6]);
      expect(report.sheetSummaries.single.hiddenColumnIndexes, [3, 4]);
    });

    test('rejects malformed evidence envelopes', () {
      expect(
        () => RosterSourceAnalysis.fromJson({
          'schema_version': '1.0',
          'source': {},
          'processing': {},
        }),
        throwsFormatException,
      );
    });
  });
}
