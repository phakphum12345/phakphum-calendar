import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:phakphum_calendar/features/shift_pay/infrastructure/shift_pay_statement_export_service.dart';

void main() {
  late ShiftPayStatementExportService service;

  setUp(() {
    service = ShiftPayStatementExportService(
      fontLoader: () async => (
        regular: pw.Font.helvetica(),
        bold: pw.Font.helvetica(),
      ),
    );
  });

  final statement = <String, dynamic>{
    'id': 'statement-1',
    'version': 2,
    'employee_id': 'E001',
    'period_start': '2026-11-01',
    'period_end': '2026-11-30',
    'status': 'issued',
    'currency_code': 'THB',
    'total_amount': '900.0000',
    'snapshot': {
      'lines': [
        {
          'line_type': 'transferred_shift',
          'date': '2026-11-28',
          'shift_type_id': 'night',
          'shift_code': 'N',
          'evidence_type': 'verified_fulfilled_shift_transfer',
          'evidence_id': '=statement-1',
          'amount': '900.0000',
        },
      ],
    },
  };

  test('CSV preserves UTF-8 BOM, quotes cells, and neutralizes formulas', () {
    final csv = service.csv(statement);

    expect(csv, startsWith('\uFEFF'));
    expect(csv, contains('"\'=statement-1"'));
    expect(csv, contains('"verified_fulfilled_shift_transfer"'));
    expect(csv, contains('"transferred_shift"'));
    expect(csv, contains('\r\n'));
  });

  test('PDF export renders a valid document from the immutable snapshot', () async {
    final bytes = await service.pdf(statement);

    expect(bytes, isA<Uint8List>());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
