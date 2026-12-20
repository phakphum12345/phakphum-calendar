import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../application/roster_ocr.dart';
import '../../application/roster_ocr_result.dart';
import '../../data/pdf_roster_page_rasterizer.dart';
import '../../data/pdf_roster_text_layer_extractor.dart';
import '../../domain/import_file.dart';
import '../../../shift_parser/domain/roster_source_location.dart';
import '../../../shift_parser/application/grid_roster_import_workflow.dart';

typedef PdfRosterFilePicker = Future<ImportFile?> Function();
typedef PdfRosterOcrRecognizer = Future<RosterOcrResult> Function(
  Uint8List imageBytes,
);

class PdfRosterImportCapture {
  const PdfRosterImportCapture({
    required this.sourceFileName,
    required this.sourceFingerprint,
    required this.pages,
    required this.pageImages,
  });

  final String sourceFileName;
  final String sourceFingerprint;
  final List<PdfRosterPageOcrInput> pages;
  final List<RosterPdfPageImage> pageImages;
}

/// Imports every PDF page as an independent OCR source unit. Text edits
/// invalidate provider geometry for that page; page coordinates are never
/// concatenated or reused across page boundaries.
class PdfRosterImportPage extends StatefulWidget {
  const PdfRosterImportPage({
    this.rasterizer = const PdfRosterPageRasterizer(),
    this.filePicker,
    this.ocrRecognizer,
    this.textLayerExtractor = const PdfrxPdfRosterTextLayerExtractor(),
    this.maxPdfDocumentBytes = 20 * 1024 * 1024,
    super.key,
  }) : assert(maxPdfDocumentBytes > 0);

  final PdfRosterPageRasterizer rasterizer;
  final PdfRosterFilePicker? filePicker;
  final PdfRosterOcrRecognizer? ocrRecognizer;
  final PdfRosterTextLayerExtractor textLayerExtractor;
  /// Enforced before reading the selected platform file into memory.
  final int maxPdfDocumentBytes;

  @override
  State<PdfRosterImportPage> createState() => _PdfRosterImportPageState();
}

class _PdfRosterImportPageState extends State<PdfRosterImportPage> {
  ImportFile? _sourceFile;
  List<RosterPdfPageImage> _pages = const [];
  List<RosterOcrResult> _ocrResults = const [];
  List<TextEditingController> _textControllers = const [];
  List<String?> _pageErrors = const [];
  List<PdfRosterPageExtractionMethod> _pageExtractionMethods = const [];
  List<String> _textLayerWarnings = const [];
  bool _working = false;
  String? _error;
  Completer<void>? _activeTextLayerCancellation;

  @override
  void dispose() {
    final cancellation = _activeTextLayerCancellation;
    if (cancellation != null && !cancellation.isCompleted) {
      cancellation.complete();
    }
    for (final controller in _textControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<ImportFile?> _pickPdfFile() async {
    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      allowMultiple: false,
      withData: false,
    );
    final file = selection?.files.single;
    if (file == null) return null;
    if (file.size > widget.maxPdfDocumentBytes) {
      throw FormatException(
        'ไฟล์ PDF มีขนาดเกินขีดจำกัด ${widget.maxPdfDocumentBytes} bytes',
      );
    }
    final bytes = file.bytes ?? await file.xFile.readAsBytes();
    if (bytes.length > widget.maxPdfDocumentBytes) {
      throw FormatException(
        'ไฟล์ PDF มีขนาดเกินขีดจำกัด ${widget.maxPdfDocumentBytes} bytes',
      );
    }
    return ImportFile(name: file.name, bytes: bytes);
  }

  Future<void> _selectPdf() async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    final cancellation = Completer<void>();
    _activeTextLayerCancellation = cancellation;
    try {
      final file = await (widget.filePicker ?? _pickPdfFile)();
      if (file == null || !mounted) return;
      if (file.extension.toLowerCase() != 'pdf') {
        throw const FormatException('กรุณาเลือกไฟล์ PDF');
      }
      // Also guard injected/file-service pickers that return bytes directly.
      if (file.bytes.length > widget.maxPdfDocumentBytes) {
        throw FormatException(
          'ไฟล์ PDF มีขนาดเกินขีดจำกัด ${widget.maxPdfDocumentBytes} bytes',
        );
      }
      PdfRosterTextLayerExtraction? textLayer;
      String? documentTextLayerFailure;
      try {
        textLayer = await widget.textLayerExtractor.extract(
          file.bytes,
          sourceName: file.name,
          cancellationSignal: cancellation.future,
        );
      } on PdfRosterTextLayerCancelledException {
        return;
      } on Object catch (error) {
        // A PDF without readable text must still reach the existing OCR path.
        documentTextLayerFailure = error.toString();
      }

      if (!mounted || cancellation.isCompleted) return;
      final pages = await widget.rasterizer.rasterize(file.bytes);
      if (!mounted || cancellation.isCompleted) return;
      final recognizer =
          widget.ocrRecognizer ?? recognizeRosterImageWithGeometry;
      final results = <RosterOcrResult>[];
      final errors = <String?>[];
      final methods = <PdfRosterPageExtractionMethod>[];

      for (final page in pages) {
        final extracted = textLayer?.pageAt(page.pageIndex);
        final geometryMatchesImage = extracted?.matchesRaster(
          rasterWidth: page.width,
          rasterHeight: page.height,
          // PdfRosterPageRasterizer uses 144 DPI by default. Matching both
          // physical dimensions rejects same-aspect-ratio pages rendered at
          // a different scale or from a different page box.
          dpi: 144,
        ) ?? false;
        if (extracted != null &&
            extracted.hasUsableTextLayer &&
            geometryMatchesImage) {
          results.add(
            RosterOcrResult(
              text: extracted.fullText,
              observations: [
                for (final fragment in extracted.fragments)
                  RosterOcrObservation(
                    id: fragment.id,
                    text: fragment.text,
                    bounds: fragment.bounds,
                  ),
              ],
            ),
          );
          errors.add(null);
          methods.add(PdfRosterPageExtractionMethod.pdfTextLayer);
          continue;
        }

        try {
          results.add(await recognizer(page.pngBytes));
          if (!mounted || cancellation.isCompleted) return;
          methods.add(PdfRosterPageExtractionMethod.ocrFallback);
          if (extracted?.failure != null) {
            errors.add(
              'PDF text layer หน้านี้อ่านไม่สำเร็จ จึงใช้ OCR จากภาพแทน: '
              '${extracted!.failure}',
            );
          } else if (extracted != null &&
              extracted.fullText.trim().isNotEmpty &&
              !geometryMatchesImage) {
            errors.add(
              'ขนาด/การหมุนของ PDF text geometry ไม่ตรงกับภาพหน้าเอกสาร; ใช้ OCR จากภาพแทน',
            );
          } else if (documentTextLayerFailure != null) {
            errors.add(
              'PDF text layer ใช้งานไม่ได้ จึงใช้ OCR จากภาพแทน: '
              '$documentTextLayerFailure',
            );
          } else {
            errors.add(null);
          }
        } on Object catch (error) {
          results.add(RosterOcrResult(text: '', observations: const []));
          methods.add(PdfRosterPageExtractionMethod.ocrFallback);
          errors.add('OCR หน้านี้ไม่สำเร็จ: $error');
        }
      }

      if (!mounted) return;
      for (final controller in _textControllers) {
        controller.dispose();
      }
      setState(() {
        _sourceFile = file;
        _pages = pages;
        _ocrResults = results;
        _textControllers = [
          for (final result in results)
            TextEditingController(text: result.text),
        ];
        _pageErrors = errors;
        _pageExtractionMethods = methods;
        _textLayerWarnings = textLayer?.warnings ?? const [];
      });
    } on PdfRosterTextLayerCancelledException {
      return;
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (identical(_activeTextLayerCancellation, cancellation)) {
        _activeTextLayerCancellation = null;
      }
      if (mounted) setState(() => _working = false);
    }
  }

  void _continue() {
    final file = _sourceFile;
    if (file == null || _pages.isEmpty || _textControllers.length != _pages.length) {
      setState(() => _error = 'กรุณาเลือกไฟล์ PDF และตรวจข้อความทุกหน้า');
      return;
    }
    final pages = <PdfRosterPageOcrInput>[];
    for (var index = 0; index < _pages.length; index++) {
      final page = _pages[index];
      final result = _ocrResults[index];
      final text = _textControllers[index].text;
      final observations = result.matchesRecognizedText(text)
          ? [
              for (var observationIndex = 0;
                  observationIndex < result.observations.length;
                  observationIndex++)
                RosterSourceObservation(
                  id: result.observations[observationIndex].id ??
                      'observation-$observationIndex',
                  text: result.observations[observationIndex].text,
                  bounds: result.observations[observationIndex].bounds,
                  confidence: result.observations[observationIndex].confidence,
                  pageIndex: page.pageIndex,
                  coordinateSpace:
                      'pdf_page_${page.pageIndex}_normalized_top_left',
                ),
            ]
          : const <RosterSourceObservation>[];
      final pageWarnings = [
        if (_pageErrors[index] != null) _pageErrors[index]!,
        ..._textLayerWarnings.where(
          (warning) => warning.startsWith('หน้า ${page.pageIndex + 1}:'),
        ),
      ];
      pages.add(
        PdfRosterPageOcrInput(
          pageIndex: page.pageIndex,
          width: page.width,
          height: page.height,
          pageFingerprint: page.pageFingerprint,
          recognizedText: text,
          sourceObservations: observations,
          extractionMethod: _pageExtractionMethods[index],
          extractionWarning:
              pageWarnings.isEmpty ? null : pageWarnings.join(' • '),
        ),
      );
    }
    Navigator.of(context).pop(
      PdfRosterImportCapture(
        sourceFileName: file.name,
        sourceFingerprint: _pages.first.sourceFingerprint,
        pages: List.unmodifiable(pages),
        pageImages: List.unmodifiable(_pages),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import ตารางเวรจาก PDF')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'ระบบจะอ่านข้อความและพิกัดจาก PDF text layer ก่อน '
                    'และใช้ OCR จากภาพเป็น fallback สำหรับหน้าที่เป็น scan หรืออ่าน text layer ไม่ได้ '
                    'แยกผลตามหน้าและให้ตรวจแก้ก่อนส่งเข้าหน้าตรวจสอบ',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _working ? null : _selectPdf,
                    icon: _working
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(_working ? 'กำลังอ่านข้อความ PDF และ OCR fallback…' : 'เลือกไฟล์ PDF'),
                  ),
                  if (_textLayerWarnings.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _textLayerWarnings.take(3).join(' • '),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  if (_pages.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${_sourceFile!.name} • ${_pages.length} หน้า • ทุกหน้าจะถูกส่งเข้าตรวจสอบ',
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _pages.isEmpty
                  ? const Center(child: Text('ยังไม่ได้เลือก PDF'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _pages.length,
                      itemBuilder: (context, index) {
                        final page = _pages[index];
                        final edited = !_ocrResults[index].matchesRecognizedText(
                          _textControllers[index].text,
                        );
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'หน้า ${page.pageIndex + 1} • ${page.width} × ${page.height}',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                                  child: Text(
                                    _pageExtractionMethods[index] ==
                                            PdfRosterPageExtractionMethod.pdfTextLayer
                                        ? 'วิธีอ่าน: PDF text layer พร้อมพิกัดข้อความ'
                                        : 'วิธีอ่าน: OCR fallback จากภาพ',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxHeight: 260),
                                  child: Image.memory(
                                    page.pngBytes,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => const Text('ไม่สามารถแสดงภาพหน้านี้ได้'),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _textControllers[index],
                                  onChanged: (_) => setState(() {}),
                                  minLines: 3,
                                  maxLines: 8,
                                  decoration: const InputDecoration(
                                    labelText: 'ข้อความที่อ่านจาก PDF หน้านี้',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                if (_pageErrors[index] != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      '${_pageErrors[index]} • สามารถแก้ไขข้อความเองได้',
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                if (edited)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 6),
                                    child: Text(
                                      'ข้อความถูกแก้ไขแล้ว: ระบบจะไม่นำพิกัด PDF/OCR เดิมของหน้านี้ไปใช้',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (_pages.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _working ? null : _continue,
                  child: const Text('ส่งทุกหน้าเข้าตรวจสอบ Grid'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
