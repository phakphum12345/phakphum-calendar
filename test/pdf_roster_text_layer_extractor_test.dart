import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_text_layer_extractor.dart';

void main() {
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
