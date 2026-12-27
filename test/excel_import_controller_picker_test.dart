import 'dart:typed_data';

import 'package:excel_ce/excel_ce.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/data/excel_reader_service.dart';
import 'package:phakphum_calendar/features/excel_import/domain/import_file.dart';
import 'package:phakphum_calendar/features/excel_import/presentation/controllers/excel_import_controller.dart';

ImportFile _workbookFile() {
  final workbook = Excel.createExcel();
  workbook.rename('Sheet1', 'Roster');
  workbook['Roster'].appendRow([TextCellValue('Anan')]);
  return ImportFile(
    name: 'roster.xlsx',
    bytes: Uint8List.fromList(workbook.encode()!),
  );
}

void main() {
  test(
    'picker cancellation leaves no partial import and retry succeeds',
    () async {
      var calls = 0;
      final controller = ExcelImportController(
        reader: ExcelReaderService(
          filePicker: () async => ++calls == 1 ? null : _workbookFile(),
        ),
      );
      addTearDown(controller.dispose);

      await controller.pickFile();
      expect(controller.state, ExcelImportState.idle);
      expect(controller.selectedFile, isNull);
      expect(controller.workbook, isNull);
      expect(controller.error, isNull);
      expect(controller.loading, isFalse);

      await controller.pickFile();
      expect(controller.state, ExcelImportState.workbookLoaded);
      expect(controller.selectedFile?.name, 'roster.xlsx');
      expect(controller.workbook, isNotNull);
      expect(controller.error, isNull);
    },
  );

  test('picker failure is retryable and clears the error', () async {
    var calls = 0;
    final controller = ExcelImportController(
      reader: ExcelReaderService(
        filePicker: () async {
          if (++calls == 1) throw StateError('picker unavailable');
          return _workbookFile();
        },
      ),
    );
    addTearDown(controller.dispose);

    await controller.pickFile();
    expect(controller.state, ExcelImportState.error);
    expect(controller.selectedFile, isNull);
    expect(controller.workbook, isNull);

    await controller.pickFile();
    expect(controller.state, ExcelImportState.workbookLoaded);
    expect(controller.error, isNull);
    expect(controller.selectedFile?.name, 'roster.xlsx');
  });
}
