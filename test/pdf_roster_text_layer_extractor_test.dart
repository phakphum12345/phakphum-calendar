import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_page_character_counter.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_text_layer_extractor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getTemporaryDirectory':
        case 'getApplicationDocumentsDirectory':
        case 'getApplicationSupportDirectory':
          return Directory.systemTemp.path;
        default:
          return null;
      }
    });
  });

  test(
    'rejects an oversized native character count before structured extraction',
    () async {
    final pdf = pw.Document()
      ..addPage(
        pw.Page(
          build: (context) => pw.Text('small fixture'),
        ),
      );
    final counter = _FixedCharacterCounter(11);
    final extractor = PdfrxPdfRosterTextLayerExtractor(
      maxCharactersPerPage: 10,
      characterCounter: counter,
    );

    final result = await extractor.extract(
      Uint8List.fromList(await pdf.save()),
      sourceName: 'oversized-text-layer.pdf',
    );

    expect(counter.calls, 1);
    expect(result.pageAt(0)?.failure, contains('preflight limit'));
    expect(result.pageAt(0)?.fragments, isEmpty);
    },
    skip: Platform.isLinux
        ? 'Linux full-suite runner does not install the PDFium native module.'
        : false,
  );

  test(
    'preflights the worst-case fragment budget before structured extraction',
    () async {
    final pdf = pw.Document()
      ..addPage(
        pw.Page(
          build: (context) => pw.Text('small fixture'),
        ),
      );
    final counter = _FixedCharacterCounter(6);
    final extractor = PdfrxPdfRosterTextLayerExtractor(
      maxCharactersPerPage: 100,
      maxFragmentsPerPage: 5,
      characterCounter: counter,
    );

    final result = await extractor.extract(
      Uint8List.fromList(await pdf.save()),
      sourceName: 'fragment-budget.pdf',
    );

    expect(counter.calls, 1);
    expect(result.pageAt(0)?.failure, contains('fragment preflight limit'));
    expect(result.pageAt(0)?.fragments, isEmpty);
    },
    skip: Platform.isLinux
        ? 'Linux full-suite runner does not install the PDFium native module.'
        : false,
  );

  test('enforces document byte limit before initializing PDFium', () async {
    const extractor = PdfrxPdfRosterTextLayerExtractor(
      maxDocumentBytes: 4,
    );
    await expectLater(
      extractor.extract(
        Uint8List.fromList([1, 2, 3, 4, 5]),
        sourceName: 'oversized.pdf',
      ),
      throwsArgumentError,
    );
  });
}


class _FixedCharacterCounter implements PdfRosterPageCharacterCounter {
  _FixedCharacterCounter(this.count);

  final int count;
  int calls = 0;

  @override
  Future<int> countCharacters(PdfDocument document, int pageIndex) async {
    calls++;
    return count;
  }
}
