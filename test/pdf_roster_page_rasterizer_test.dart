import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:printing/printing.dart';
import 'package:phakphum_calendar/features/excel_import/data/pdf_roster_page_rasterizer.dart';

void main() {
  test('keeps each rasterized PDF page in its own source unit', () async {
    final rasterizer = PdfRosterPageRasterizer(
      backend: _FakePdfRasterBackend([
        _pixel(1, 1, [255, 0, 0, 255]),
        _pixel(2, 1, [0, 255, 0, 255, 0, 0, 255, 255]),
      ]),
    );

    final pages = await rasterizer.rasterize(
      Uint8List.fromList([37, 80, 68, 70]),
    );

    expect(pages, hasLength(2));
    expect(pages[0].pageIndex, 0);
    expect(pages[1].pageIndex, 1);
    expect(pages[0].sourceFingerprint, pages[1].sourceFingerprint);
    expect(pages[0].pageFingerprint, isNot(pages[1].pageFingerprint));
    expect(pages[0].sourceUnitId, isNot(pages[1].sourceUnitId));
    expect(pages[0].width, 1);
    expect(pages[1].width, 2);
  });

  test('rejects oversized PDF before invoking raster backend', () async {
    final backend = _FakePdfRasterBackend([]);
    final rasterizer = PdfRosterPageRasterizer(
      backend: backend,
      maxDocumentBytes: 3,
    );

    await expectLater(
      rasterizer.rasterize(Uint8List.fromList([1, 2, 3, 4])),
      throwsArgumentError,
    );
    expect(backend.calls, 0);
  });

  test('stops when page count exceeds the configured limit', () async {
    final rasterizer = PdfRosterPageRasterizer(
      backend: _FakePdfRasterBackend([
        _pixel(1, 1, [255, 0, 0, 255]),
        _pixel(1, 1, [0, 255, 0, 255]),
      ]),
      maxPages: 1,
    );

    await expectLater(
      rasterizer.rasterize(Uint8List.fromList([1])),
      throwsStateError,
    );
  });

  test('rejects invalid raster dimensions before encoding', () async {
    final rasterizer = PdfRosterPageRasterizer(
      backend: _FakePdfRasterBackend([_pixel(3, 3, List.filled(36, 255))]),
      maxPagePixels: 4,
    );

    await expectLater(
      rasterizer.rasterize(Uint8List.fromList([1])),
      throwsStateError,
    );
  });


  test('enforces the cumulative decoded pixel budget across PDF pages', () async {
    final rasterizer = PdfRosterPageRasterizer(
      backend: _FakePdfRasterBackend([
        _pixel(2, 2, List.filled(16, 255)),
        _pixel(2, 2, List.filled(16, 255)),
      ]),
      maxPagePixels: 4,
      maxTotalPagePixels: 4,
    );

    await expectLater(
      rasterizer.rasterize(Uint8List.fromList([1])),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('aggregate page pixel budget'),
        ),
      ),
    );
  });

  test('enforces the cumulative PNG output budget', () async {
    final rasterizer = PdfRosterPageRasterizer(
      backend: _FakePdfRasterBackend([
        _pixel(1, 1, [255, 0, 0, 255]),
        _pixel(1, 1, [0, 255, 0, 255]),
      ]),
      maxTotalPngBytes: 1,
    );

    await expectLater(
      rasterizer.rasterize(Uint8List.fromList([1])),
      throwsStateError,
    );
  });

  test('rejects invalid DPI', () async {
    final rasterizer = PdfRosterPageRasterizer(
      backend: _FakePdfRasterBackend([]),
    );

    await expectLater(
      rasterizer.rasterize(Uint8List.fromList([1]), dpi: 301),
      throwsArgumentError,
    );
  });
}

PdfRaster _pixel(int width, int height, List<int> rgba) =>
    PdfRaster(width, height, Uint8List.fromList(rgba));

class _FakePdfRasterBackend implements PdfRosterRasterBackend {
  _FakePdfRasterBackend(this.rasters);

  final List<PdfRaster> rasters;
  int calls = 0;

  @override
  Stream<PdfRaster> raster(Uint8List document, {required double dpi}) {
    calls++;
    return Stream.fromIterable(rasters);
  }
}
