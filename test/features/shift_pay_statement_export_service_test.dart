import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_pay/infrastructure/shift_pay_statement_export_service.dart';

void main() {
  late ShiftPayStatementExportService service;

  setUp(() {
    service = ShiftPayStatementExportService();
  });

  final statement = <String, dynamic>{
    'id': 'statement-1',
    'version': 2,
    'employee_id': 'E001',
    'period_start': '2026-11-01',
    'period_end': '2026-11-30',
    'status': 'issued',
    'currency_code': 'THB',
    'total_amount': '3200.0000',
    'snapshot': {
      'lines': [
        {
          'line_type': 'transferred_shift',
          'date': '2026-11-27',
          'shift_type_id': 'night',
          'shift_code': 'N',
          'evidence_type': 'verified_fulfilled_shift_transfer',
          'evidence_id': '=statement-1',
          'amount': '900.0000',
        },
        {
          'line_type': 'worked_hours',
          'date': '2026-11-28',
          'actual_hours': '7.50',
          'base_hourly_rate': '200.0000',
          'base_amount': '1500.0000',
          'premium_amount': '0.0000',
          'evidence_type': 'approved_work_confirmation',
          'evidence_id': 'hourly-confirmation-1',
          'amount': '1500.0000',
        },
        {
          'line_type': 'accepted_task',
          'date': '2026-11-30',
          'task_description': 'Prepare imaging report',
          'reported_task_units': '5.50',
          'accepted_task_units': '3.50',
          'base_task_rate': '250.0000',
          'evidence_type': 'manager_accepted_task_units',
          'evidence_id': 'task-confirmation-1',
          'amount': '875.0000',
        },
        {
          'line_type': 'worked_day',
          'date': '2026-11-29',
          'workday_units': '1.00',
          'base_daily_rate': '800.0000',
          'evidence_type': 'approved_work_confirmation_day_aggregate',
          'evidence_id': 'daily-confirmation-1',
          'amount': '800.0000',
        },
      ],
    }
  };

  test('CSV preserves UTF-8 BOM, quotes cells, and neutralizes formulas', () {
    final csv = service.csv(statement);

    expect(csv, startsWith('\uFEFF'));
    expect(csv, contains('"\'=statement-1"'));
    expect(csv, contains('"verified_fulfilled_shift_transfer"'));
    expect(csv, contains('"transferred_shift"'));
    expect(csv, contains('"7.50"'));
    expect(csv, contains('"1.00"'));
    expect(csv, contains('"800.0000"'));
    expect(csv, contains('"200.0000"'));
    expect(csv, contains('"Prepare imaging report"'));
    expect(csv, contains('"3.50"'));
    expect(csv, contains('"250.0000"'));
    expect(csv, contains('"manager_accepted_task_units"'));
    expect(csv, contains('"1500.0000"'));
    expect(csv, contains('\r\n'));
  });

  test('personal-only CSV exports nested estimate lines and preserves limitations', () {
    final personalStatement = <String, dynamic>{
      'id': 'personal-statement-1',
      'version': 2,
      'period_start': '2026-11-01',
      'period_end': '2026-11-30',
      'status': 'issued',
      'currency_code': 'THB',
      'total_amount': '1700.0000',
      'snapshot': {
        'document_type': 'personal_only',
        'not_payroll_statement': true,
        'organization_approval': false,
        'work_evidence': 'self_reported_unverified',
        'estimate_snapshot': {
          'kind': 'personal_shift_pay_estimate',
          'lines': [
            {
              'line_type': 'personal_work_estimate',
              'evidence_type': 'self_reported_unverified',
              'date': '2026-11-27',
              'shift_type_id': 'night',
              'units': '2.0000',
              'unit': 'shift',
              'compensation_basis': 'per_shift',
              'base_rate': '850.0000',
              'amount': '1700.0000',
            },
            {
              'line_type': 'personal_work_estimate',
              'evidence_type': 'self_reported_unverified',
              'date': '2026-11-28',
              'task_description_self_reported': '=IMPORTDATA("https://example.test")',
              'actual_hours_self_reported': '7.50',
              'units': '7.5000',
              'unit': 'hour',
              'compensation_basis': 'hourly',
              'base_rate': '200.0000',
              'amount': '1500.0000',
            },
          ],
        },
      },
    };

    final csv = service.csv(personalStatement);

    expect(csv, contains('"personal_only"'));
    expect(csv, contains('"true"'));
    expect(csv, contains('"personal_work_estimate"'));
    expect(csv, contains('"2.0000"'));
    expect(csv, contains('"shift"'));
    expect(csv, contains('"per_shift"'));
    expect(csv, contains('"850.0000"'));
    expect(csv, contains('"7.50"'));
    expect(csv, contains('"hourly"'));
    expect(csv, contains('"\'=IMPORTDATA(""https://example.test"")"'));
    expect(csv, contains('"self_reported_unverified"'));
    expect(csv, contains('"1700.0000"'));
  });

  test('PDF export renders a valid document from the immutable snapshot', () async {
    final bytes = await service.pdf(statement);

    expect(bytes, isA<Uint8List>());
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
