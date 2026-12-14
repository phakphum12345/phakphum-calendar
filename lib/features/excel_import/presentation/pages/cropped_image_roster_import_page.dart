import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as image;
import 'package:ios_vision_ocr/ios_vision_ocr.dart';

import '../../application/roster_ocr.dart';
import '../../application/roster_ocr_result.dart';
import '../../application/roster_ocr_layout_candidate.dart';
import '../../../shift_parser/application/roster_crop_measurement.dart';
import '../../../shift_parser/domain/roster_crop_geometry.dart';
import '../../../shift_parser/domain/roster_source_location.dart';
import '../../../shift_parser/data/roster_analysis_api_client.dart';

class CroppedImageRosterCapture {
  const CroppedImageRosterCapture({
    required this.text,
    required this.sourceFingerprint,
    required this.sourceFileName,
    required this.ocrResult,
    required this.ocrGeometryMatchesText,
    required this.imageProvenance,
    this.croppedImageBytes,
  });

  final String text;
  final String sourceFingerprint;
  final String sourceFileName;

  /// Original provider result is retained even when the reviewer edits text.
  /// Consumers must not use its geometry unless [ocrGeometryMatchesText].
  final RosterOcrResult ocrResult;
  final bool ocrGeometryMatchesText;

  /// Exposes provider geometry to downstream consumers only while it still
  /// describes the reviewed text. [ocrResult] always retains the raw evidence.
  List<RosterSourceObservation> get currentTextSourceObservations =>
      ocrGeometryMatchesText ? ocrResult.sourceObservations : const [];

  final RosterImageProvenance imageProvenance;
  /// Exact cropped bitmap supplied to the OCR provider; held in memory only.
  final Uint8List? croppedImageBytes;
}

/// Selects, orientation-normalizes, crops and recognizes a roster image using
/// the configured private server or the existing local Web/iOS OCR provider.
///
/// Crop bounds come from crop_your_image's measured ImageBasedRect. The same
/// EXIF-normalized image parser is used by the crop widget and by the dimension
/// audit, so the recorded rectangle and the actual crop share one coordinate
/// space. No crop dimensions are inferred from the output bitmap.
class CroppedImageRosterImportPage extends StatefulWidget {
  const CroppedImageRosterImportPage({this.serverAnalysisClient, super.key});

  final RosterAnalysisApiClient? serverAnalysisClient;

  @override
  State<CroppedImageRosterImportPage> createState() =>
      _CroppedImageRosterImportPageState();
}

class _CroppedImageRosterImportPageState
    extends State<CroppedImageRosterImportPage> {
  final _picker = ImagePicker();
  final _cropController = CropController();
  final _textController = TextEditingController();

  Uint8List? _originalBytes;
  Uint8List? _cropDisplayBytes;
  Uint8List? _croppedBytes;
  image.Image? _normalizedOriginalImage;
  String? _originalFingerprint;
  String? _sourceFingerprint;
  String? _sourceFileName;
  RosterImageProvenance? _imageProvenance;
  RosterOcrResult? _ocrResult;
  Rect? _cropRectInDisplayImage;
  int _quarterTurnsClockwise = 0;
  bool _cropReady = false;
  String? _error;
  bool _working = false;

  bool get _ocrGeometryMatchesEditedText =>
      _ocrResult?.matchesRecognizedText(_textController.text) ?? false;

  int? get _normalizedWidth => _normalizedOriginalImage?.width;
  int? get _normalizedHeight => _normalizedOriginalImage?.height;

  int? get _displayWidth {
    final image = _normalizedOriginalImage;
    if (image == null) return null;
    return _quarterTurnsClockwise.isOdd ? image.height : image.width;
  }

  int? get _displayHeight {
    final image = _normalizedOriginalImage;
    if (image == null) return null;
    return _quarterTurnsClockwise.isOdd ? image.width : image.height;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickCropAndRecognize(ImageSource source) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
      _originalBytes = null;
      _cropDisplayBytes = null;
      _croppedBytes = null;
      _normalizedOriginalImage = null;
      _originalFingerprint = null;
      _sourceFingerprint = null;
      _sourceFileName = null;
      _imageProvenance = null;
      _ocrResult = null;
      _cropRectInDisplayImage = null;
      _quarterTurnsClockwise = 0;
      _cropReady = false;
      _textController.clear();
    });
    try {
      if (!kIsWeb &&
          defaultTargetPlatform != TargetPlatform.iOS &&
          !(widget.serverAnalysisClient?.isConfigured ?? false)) {
        throw UnsupportedError(
          'รุ่นทดลองนี้รองรับ OCR ภาษาไทยบนเว็บ และ iPhone/iPad เท่านั้น',
        );
      }
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 100,
      );
      if (picked == null || !mounted) return;

      final originalBytes = await picked.readAsBytes();
      if (!mounted) return;
      final normalizedDetail = parseExifNormalizedRosterImage(originalBytes);
      final normalizedImage = normalizedDetail.image;
      final originalFingerprint = 'sha256:${sha256.convert(originalBytes)}';

      setState(() {
        _originalBytes = originalBytes;
        _cropDisplayBytes = originalBytes;
        _normalizedOriginalImage = normalizedImage;
        _originalFingerprint = originalFingerprint;
        _sourceFileName = picked.name;
        _cropRectInDisplayImage = null;
        _cropReady = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _rotateCropClockwise() {
    final original = _normalizedOriginalImage;
    if (_working || original == null) return;

    final nextTurns = (_quarterTurnsClockwise + 1) % 4;
    final rotated = nextTurns == 0
        ? original
        : image.copyRotate(original, angle: nextTurns * 90);
    final displayBytes = nextTurns == 0
        ? _originalBytes
        : Uint8List.fromList(image.encodePng(rotated));
    if (displayBytes == null) return;

    setState(() {
      _quarterTurnsClockwise = nextTurns;
      _cropDisplayBytes = displayBytes;
      _cropRectInDisplayImage = null;
      _cropReady = false;
      _croppedBytes = null;
      _sourceFingerprint = null;
      _imageProvenance = null;
      _ocrResult = null;
      _textController.clear();
      _error = null;
    });
  }

  void _cropAndRecognize() {
    if (_working || !_cropReady || _cropRectInDisplayImage == null) return;
    setState(() {
      _working = true;
      _error = null;
      _croppedBytes = null;
      _sourceFingerprint = null;
      _imageProvenance = null;
      _ocrResult = null;
      _textController.clear();
    });
    _cropController.crop();
  }

  void _handleCropResult(CropResult result) {
    switch (result) {
      case CropSuccess(:final croppedImage):
        unawaited(_recognizeCroppedImage(croppedImage));
      case CropFailure(:final cause):
        if (mounted) {
          setState(() {
            _working = false;
            _error = cause.toString();
          });
        }
    }
  }

  Future<RosterOcrResult> _recognizeWithServer({
    required Uint8List imageBytes,
    required String filename,
    required int width,
    required int height,
  }) async {
    final client = widget.serverAnalysisClient;
    if (client == null || !client.isConfigured) {
      throw StateError('Private roster OCR service is not configured.');
    }
    final analysis = await client.inspectImage(
      bytes: imageBytes,
      filename: filename,
    );
    if (!analysis.isImage) {
      throw const FormatException('The processing service did not return image OCR evidence.');
    }
    final source = analysis.source;
    final expectedFingerprint = 'sha256:' + sha256.convert(imageBytes).toString();
    if (source['sha256']?.toString() != expectedFingerprint.substring(7) ||
        source['width'] != width ||
        source['height'] != height) {
      throw StateError('Server OCR evidence does not match the selected crop.');
    }

    final ocr = analysis.evidence;
    final text = ocr['text']?.toString() ?? '';
    final rawTokens = ocr['tokens'];
    final observations = <RosterOcrObservation>[];
    if (rawTokens is List) {
      for (var index = 0; index < rawTokens.length; index++) {
        final rawToken = rawTokens[index];
        if (rawToken is! Map) continue;
        final token = rawToken.map((key, value) => MapEntry(key.toString(), value));
        final box = token['box'];
        if (box is! Map) continue;
        final left = box['left'];
        final top = box['top'];
        final boxWidth = box['width'];
        final boxHeight = box['height'];
        if (left is! int ||
            top is! int ||
            boxWidth is! int ||
            boxHeight is! int ||
            left < 0 ||
            top < 0 ||
            boxWidth <= 0 ||
            boxHeight <= 0 ||
            left + boxWidth > width ||
            top + boxHeight > height) {
          continue;
        }
        final tokenText = token['text']?.toString() ?? '';
        if (tokenText.trim().isEmpty) continue;
        final rawConfidence = token['confidence'];
        final confidence = rawConfidence is num &&
                rawConfidence >= 0 &&
                rawConfidence <= 100
            ? rawConfidence.toDouble()
            : null;
        observations.add(
          RosterOcrObservation(
            id: 'python-ocr-$index',
            text: tokenText,
            confidence: confidence,
            bounds: RosterSourceBounds(
              left: left / width,
              top: top / height,
              right: (left + boxWidth) / width,
              bottom: (top + boxHeight) / height,
            ),
          ),
        );
      }
    }
    return RosterOcrResult(text: text, observations: observations);
  }

  Future<void> _recognizeCroppedImage(Uint8List cropOutputBytes) async {
    try {
      final originalBytes = _originalBytes;
      final originalFingerprint = _originalFingerprint;
      final fileName = _sourceFileName;
      final cropRect = _cropRectInDisplayImage;
      final originalWidth = _normalizedWidth;
      final originalHeight = _normalizedHeight;
      final displayWidth = _displayWidth;
      final displayHeight = _displayHeight;
      final originalImage = _normalizedOriginalImage;
      if (originalBytes == null ||
          originalFingerprint == null ||
          fileName == null ||
          cropRect == null ||
          originalWidth == null ||
          originalHeight == null ||
          displayWidth == null ||
          displayHeight == null ||
          originalImage == null) {
        throw StateError('Measured crop geometry or source image is unavailable.');
      }

      final displayPixelRect = RosterCropMeasurement.fromImageBasedRect(
        cropRect,
        imageWidth: displayWidth,
        imageHeight: displayHeight,
      );
      final originalPixelRect = RosterCropGeometry(
        originalWidth: originalWidth,
        originalHeight: originalHeight,
        decodedWidth: displayWidth,
        decodedHeight: displayHeight,
        quarterTurnsClockwise: _quarterTurnsClockwise,
        cropRect: RosterCropRect(
          left: displayPixelRect.left.toDouble(),
          top: displayPixelRect.top.toDouble(),
          right: displayPixelRect.right.toDouble(),
          bottom: displayPixelRect.bottom.toDouble(),
        ),
      ).toOriginalImagePixelRect();

      final decodedCrop = image.decodeImage(cropOutputBytes);
      if (decodedCrop == null) {
        throw const FormatException('Unable to decode the cropped roster image.');
      }
      // OCR boxes must be in the same orientation-normalized axes as the
      // original-image crop rectangle. Undo any user-selected quarter turn.
      final uprightCrop = _quarterTurnsClockwise == 0
          ? image.bakeOrientation(decodedCrop)
          : image.copyRotate(
              decodedCrop,
              angle: -90 * _quarterTurnsClockwise,
            );
      final ocrBytes = Uint8List.fromList(image.encodePng(uprightCrop));
      final croppedFingerprint = 'sha256:${sha256.convert(ocrBytes)}';
      final provenance = RosterImageProvenance(
        sourceFileName: fileName,
        originalFingerprint: originalFingerprint,
        croppedFingerprint: croppedFingerprint,
        originalWidth: originalWidth,
        originalHeight: originalHeight,
        croppedWidth: uprightCrop.width,
        croppedHeight: uprightCrop.height,
        cropRectInOriginalImage: originalPixelRect,
      );

      if (!mounted) return;
      setState(() {
        _croppedBytes = ocrBytes;
        _sourceFingerprint = croppedFingerprint;
        _imageProvenance = provenance;
      });

      final RosterOcrResult ocrResult;
      if (widget.serverAnalysisClient?.isConfigured == true) {
        ocrResult = await _recognizeWithServer(
          imageBytes: ocrBytes,
          filename: 'roster-crop.png',
          width: uprightCrop.width,
          height: uprightCrop.height,
        );
      } else if (kIsWeb) {
        ocrResult = await recognizeRosterImageWithGeometry(ocrBytes);
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final payload = await const IosVisionOcr()
            .recognizeTextWithGeometryBytes(ocrBytes);
        ocrResult = RosterOcrResult.fromMap(Map<String, dynamic>.from(payload));
      } else {
        throw UnsupportedError('OCR ต้องใช้ Backend หรือ Web/iOS Vision');
      }
      if (!mounted) return;
      _ocrResult = ocrResult;
      _textController.text = ocrResult.text.trim();
      if (ocrResult.text.trim().isEmpty) {
        setState(() {
          _error = 'OCR ไม่พบข้อความ กรุณาลองคร็อปให้ชิดตารางและภาพคมชัดขึ้น';
        });
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _returnForReview() {
    final fingerprint = _sourceFingerprint;
    final fileName = _sourceFileName;
    final text = _textController.text.trim();
    final provenance = _imageProvenance;
    if (fingerprint == null ||
        fileName == null ||
        provenance == null ||
        text.isEmpty) {
      setState(() => _error = 'กรุณาเลือกภาพ คร็อป และตรวจข้อความ OCR ก่อน');
      return;
    }
    Navigator.of(context).pop(
      CroppedImageRosterCapture(
        text: text,
        sourceFingerprint: fingerprint,
        sourceFileName: fileName,
        ocrResult: _ocrResult ??
            RosterOcrResult(text: text, observations: const []),
        ocrGeometryMatchesText: _ocrGeometryMatchesEditedText,
        imageProvenance: provenance,
        croppedImageBytes: _croppedBytes == null
            ? null
            : Uint8List.fromList(_croppedBytes!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ocrGeometryCurrent = _ocrGeometryMatchesEditedText;
    final layoutCandidate = !ocrGeometryCurrent
        ? null
        : RosterOcrLayoutCandidate.build(
            visualLines: _ocrResult!.visualLines,
          );
    final cropBytes = _cropDisplayBytes;
    return Scaffold(
      appBar: AppBar(title: const Text('Import ภาพตารางเวร')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'เลือกภาพตารางเวร แล้วปรับกรอบคร็อปให้เหลือเฉพาะตาราง '
              'ระบบจะอ่านข้อความและให้แก้ไขก่อนส่งเข้าหน้าตรวจสอบ',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _working
                      ? null
                      : () => _pickCropAndRecognize(ImageSource.gallery),
                  icon: _working
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_library_outlined),
                  label: Text(
                    _working ? 'กำลังเตรียมภาพ…' : 'เลือกจากคลังรูป',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _working
                      ? null
                      : () => _pickCropAndRecognize(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('ถ่ายภาพ'),
                ),
              ],
            ),
            if (cropBytes != null && _croppedBytes == null) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 360,
                child: Crop(
                  key: ValueKey('roster-crop-$_quarterTurnsClockwise'),
                  image: cropBytes,
                  controller: _cropController,
                  imageParser: parseExifNormalizedRosterImage,
                  initialRectBuilder: InitialRectBuilder.withBuilder(
                    (viewportRect, imageRect) => imageRect,
                  ),
                  interactive: true,
                  onMoved: (_, imageRect) {
                    if (mounted) {
                      setState(() => _cropRectInDisplayImage = imageRect);
                    }
                  },
                  onStatusChanged: (status) {
                    if (!mounted) return;
                    if (status == CropStatus.ready && !_cropReady) {
                      setState(() => _cropReady = true);
                    } else if (status == CropStatus.loading && _cropReady) {
                      setState(() => _cropReady = false);
                    }
                  },
                  onCropped: _handleCropResult,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _working ? null : _rotateCropClockwise,
                    icon: const Icon(Icons.rotate_right),
                    label: const Text('หมุนภาพ 90°'),
                  ),
                  FilledButton.icon(
                    onPressed: _working || !_cropReady || _cropRectInDisplayImage == null
                        ? null
                        : _cropAndRecognize,
                    icon: const Icon(Icons.crop),
                    label: Text(_working ? 'กำลังคร็อป/อ่าน OCR…' : 'คร็อปและอ่าน OCR'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'พิกัดกรอบคร็อปวัดจากภาพจริงหลังปรับ EXIF แล้ว '
                'การหมุนแต่ละครั้งจะถูกแปลงกลับสู่แกนภาพต้นฉบับ',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (_croppedBytes != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _croppedBytes!,
                  fit: BoxFit.contain,
                  height: 220,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _textController,
                onChanged: (_) => setState(() {}),
                minLines: 8,
                maxLines: 18,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'ผล OCR (แก้ไขได้)',
                  helperText:
                      'รองรับพนักงานเป็นแถวหรือเป็นคอลัมน์ ใช้ | หรือ Tab คั่น '
                      'และต้องมีวันที่เต็มอย่างน้อย 2 วัน เช่น 01/12/2569',
                  alignLabelWithHint: true,
                ),
              ),
              if (_ocrResult != null && !ocrGeometryCurrent)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'ข้อความ OCR ถูกแก้ไขแล้ว ระบบจะไม่นำพิกัดคำ OCR ชุดเดิมไปผูกกับข้อความใหม่ '
                    'หากต้องการใช้หลักฐานตำแหน่ง กรุณาอ่าน OCR ใหม่จากภาพต้นฉบับ',
                    style: TextStyle(color: Colors.deepOrange),
                  ),
                ),
              if (layoutCandidate != null) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'หลักฐานโครงสร้างจากตำแหน่ง OCR',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'พบแนวข้อความ ${layoutCandidate.rows.length} แถว '
                          'และแนวจัดแนวแนวนอน ${layoutCandidate.columns.length} แนว',
                        ),
                        if (!layoutCandidate.hasTwoDimensionalEvidence)
                          const Text(
                            'หลักฐานยังไม่พอประเมินโครงสร้างตารางสองมิติ',
                          ),
                        const SizedBox(height: 6),
                        const Text(
                          'แนวเหล่านี้เป็นสมมติฐานจากกรอบ OCR ไม่ใช่เซลล์จริง '
                          'และไม่ระบุว่าเป็นชื่อ วันที่ หรือรหัสเวร '
                          'หากแก้ข้อความ OCR ตำแหน่งเดิมยังอ้างอิงผล OCR ก่อนแก้ไข',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _working ? null : _returnForReview,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('ใช้ข้อความนี้เพื่อตรวจสอบตารางเวร'),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'ข้อจำกัดรุ่นทดลอง: รองรับตารางแนวนอนและแนวตั้งที่ตรวจพบแกนวันที่เต็ม '
              'อย่างน้อย 2 วัน และชื่อบุคลากรอยู่บนอีกแกนหนึ่ง '
              'กรณีหัวตารางซ้อนหรือแกนวันที่กำกวมต้องตรวจแก้ข้อความ OCR ก่อน '
              'ระบบไม่เดารหัสเวรหรือเวลา และยังไม่บันทึก Schedule ในหน้านี้',
            ),
          ],
        ),
      ),
    );
  }
}
