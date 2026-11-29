import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Loads fonts that can render Thai and Latin text in statement exports.
typedef ShiftPayStatementFontLoader =
    Future<({pw.Font regular, pw.Font bold})> Function();

/// Creates portable exports from the server-owned immutable statement snapshot.
class ShiftPayStatementExportService {
  ShiftPayStatementExportService({ShiftPayStatementFontLoader? fontLoader})
    : _fontLoader = fontLoader ?? _loadThaiFonts;

  final ShiftPayStatementFontLoader _fontLoader;

  static const _thaiFontUrl =
      'https://raw.githubusercontent.com/google/fonts/main/'
      'ofl/notosansthai/NotoSansThai%5Bwdth,wght%5D.ttf';
  static Future<({pw.Font regular, pw.Font bold})>? _cachedFonts;

  static Future<({pw.Font regular, pw.Font bold})> _loadThaiFonts() async {
    return _cachedFonts ??= _downloadThaiFonts();
  }

  static Future<({pw.Font regular, pw.Font bold})> _downloadThaiFonts() async {
    final response = await http.get(Uri.parse(_thaiFontUrl));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw StateError('Thai PDF font could not be loaded.');
    }
    final data = ByteData.sublistView(response.bodyBytes);
    final regular = pw.Font.ttf(data);
    final bold = pw.Font.ttf(ByteData.sublistView(response.bodyBytes));
    return (regular: regular, bold: bold);
  }

  String csv(Map<String, dynamic> statement) {
    final snapshot = statement['snapshot'];
    final lines = snapshot is Map && snapshot['lines'] is List
        ? snapshot['lines'] as List
        : const <dynamic>[];
    final rows = <List<Object?>>[
      [
        'statement_id',
        'version',
        'employee_id',
        'period_start',
        'period_end',
        'status',
        'currency_code',
        'line_type',
        'date',
        'shift_type_id',
        'shift_code',
        'actual_hours',
        'workday_units',
        'task_description',
        'reported_task_units',
        'accepted_task_units',
        'base_task_rate',
        'base_daily_rate',
        'base_hourly_rate',
        'base_amount',
        'premium_amount',
        'evidence_type',
        'evidence_id',
        'amount',
      ],
      for (final item in lines)
        if (item is Map)
          [
            statement['id'],
            statement['version'],
            statement['employee_id'],
            statement['period_start'],
            statement['period_end'],
            statement['status'],
            statement['currency_code'],
            item['line_type'],
            item['date'],
            item['shift_type_id'],
            item['shift_code'],
            item['actual_hours'],
            item['workday_units'],
            item['task_description'],
            item['reported_task_units'],
            item['accepted_task_units'],
            item['base_task_rate'],
            item['base_daily_rate'],
            item['base_hourly_rate'],
            item['base_amount'],
            item['premium_amount'],
            item['evidence_type'],
            item['evidence_id'],
            item['amount'],
          ],
    ];
    return '\uFEFF${rows.map((row) => row.map(_csvCell).join(',')).join('\r\n')}';
  }

  String _csvCell(Object? value) {
    var text = value?.toString() ?? '';
    if (RegExp(r'^\s*[=+@-]').hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  Future<Uint8List> pdf(Map<String, dynamic> statement) async {
    final fonts = await _fontLoader();
    final document = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: [fonts.regular],
      ),
    );
    final snapshot = statement['snapshot'];
    final lines = snapshot is Map && snapshot['lines'] is List
        ? snapshot['lines'] as List
        : const <dynamic>[];
    final rows = <List<String>>[
      ['รายการ', 'วันที่', 'เวร', 'รายละเอียดงาน', 'หน่วยที่รับรอง', 'ชั่วโมง', 'วันทำงาน', 'อัตรา', 'หลักฐาน', 'จำนวน'],
      for (final item in lines)
        if (item is Map)
          [
            _display(item['line_type']),
            _display(item['date']),
            _display(item['shift_code']),
            _display(item['task_description']),
            _display(item['accepted_task_units']),
            _display(item['actual_hours']),
            _display(item['workday_units']),
            _display(item['base_task_rate'] ?? item['base_daily_rate'] ?? item['base_hourly_rate']),
            _display(item['evidence_type']),
            '${_display(item['amount'])} ${_display(statement['currency_code'])}',
          ],
    ];
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Text(
                'ใบสรุปค่าตอบแทน • ${_display(statement['employee_id'])}',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '${context.pageNumber} / ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ),
        build: (context) => [
          pw.Text(
            'ใบสรุปค่าตอบแทนประจำเดือน',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text('รหัสพนักงาน: ${_display(statement['employee_id'])}'),
          pw.Text(
            'รอบ: ${_display(statement['period_start'])} ถึง ${_display(statement['period_end'])}',
          ),
          pw.Text(
            'ฉบับที่: ${_display(statement['version'])} • สถานะ: ${_display(statement['status'])}',
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            data: rows,
            headerCount: 1,
            cellAlignment: pw.Alignment.centerLeft,
            cellPadding: const pw.EdgeInsets.all(5),
            headerStyle: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 7),
            border: pw.TableBorder.all(
              color: PdfColors.grey400,
              width: 0.5,
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'ยอดรวม: ${_display(statement['total_amount'])} ${_display(statement['currency_code'])}',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            'เอกสารนี้สร้างจากข้อมูล snapshot ของใบสรุปที่ออกโดยระบบ ไม่ใช่หลักฐานการโอนเงินหรือใบเสร็จรับเงิน',
            style: const pw.TextStyle(fontSize: 8),
          ),
          pw.Text(
            'Statement ID: ${_display(statement['id'])}',
            style: const pw.TextStyle(fontSize: 7),
          ),
        ],
      ),
    );
    return document.save();
  }

  String _display(Object? value) => value?.toString() ?? '';
}
