import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_cropper_gdx_plus/image_cropper_gdx_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as image;
import 'package:ios_vision_ocr/ios_vision_ocr.dart';
import '../../application/roster_ocr.dart';
import '../../application/roster_ocr_result.dart';
import '../../application/roster_ocr_layout_candidate.dart';

class CroppedImageRosterCapture {
  const CroppedImageRosterCapture({
    required this.text,
    required this.sourceFingerprint,
    required this.sourceFileName,
    required this.ocrResult,
    required this.imageProvenance,
  });

  final String text;
  final String sourceFingerprint;
  final String sourceFileName;
  final RosterOcrResult ocrResult;
  final RosterImageProvenance imageProvenance;
}

/// Selects, crops and locally recognizes a roster screenshot.
///
/// The OCR output remains editable. The capture carries original/cropped image
/// fingerprints and measured dimensions; crop-to-original geometry stays unknown
/// until the cropper exposes its actual crop rectangle.
class CroppedImageRosterImportPage extends StatefulWidget {
  const CroppedImageRosterImportPage({super.key});

  @override
  State<CroppedImageRosterImportPage> createState() =>
      _CroppedImageRosterImportPageState();
}

class _CroppedImageRosterImportPageState
    extends State<CroppedImageRosterImportPage> {
  final _picker = ImagePicker();
  final _cropper = ImageCropper();
  final _textController = TextEditingController();
  Uint8List? _croppedBytes;
  String? _sourceFingerprint;
  String? _sourceFileName;
  RosterImageProvenance? _imageProvenance;
  String? _error;
  RosterOcrResult? _ocrResult;
  bool _working = false;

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
      _croppedBytes = null;
      _sourceFingerprint = null;
      _sourceFileName = null;
      _imageProvenance = null;
      _ocrResult = null;
      _textController.clear();
    });
    try {
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.iOS) {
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
      final originalImage = image.decodeImage(originalBytes);
      if (originalImage == null) {
        throw const FormatException('ไม่สามารถอ่านขนาดภาพต้นฉบับได้');
      }
      final originalFingerprint = 'sha256:${sha256.convert(originalBytes)}';
      final cropped = await _cropper.cropImage(
        sourcePath: picked.path,
        maxWidth: 4096,
        maxHeight: 4096,
        compressFormat: ImageCompressFormat.png,
        uiSettings: [
          AndroidUiSettings(toolbarTitle: 'คร็อปตารางเวร'),
          IOSUiSettings(title: 'คร็อปตารางเวร'),
          if (kIsWeb) WebUiSettings(context: context),
        ],
      );
      if (cropped == null || !mounted) return;
      final bytes = await cropped.readAsBytes();
      if (bytes.isEmpty) {
        throw const FormatException('ภาพที่คร็อปไม่มีข้อมูล');
      }
      final croppedImage = image.decodeImage(bytes);
      if (croppedImage == null) {
        throw const FormatException('ไม่สามารถอ่านขนาดภาพที่คร็อปได้');
      }
      final croppedFingerprint = 'sha256:${sha256.convert(bytes)}';
      final provenance = RosterImageProvenance(
        sourceFileName: picked.name,
        originalFingerprint: originalFingerprint,
        croppedFingerprint: croppedFingerprint,
        originalWidth: originalImage.width,
        originalHeight: originalImage.height,
        croppedWidth: croppedImage.width,
        croppedHeight: croppedImage.height,
        // The cropper returns the cropped file, not its crop rectangle.
        // Never derive original-image coordinates from output dimensions.
        cropRectInOriginalImage: null,
      );
      setState(() {
        _croppedBytes = bytes;
        _sourceFingerprint = croppedFingerprint;
        _sourceFileName = picked.name;
        _imageProvenance = provenance;
      });

      final RosterOcrResult ocrResult;
      if (kIsWeb) {
        ocrResult = await recognizeRosterImageWithGeometry(bytes);
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final payload = await const IosVisionOcr()
            .recognizeTextWithGeometry(cropped.path);
        ocrResult = RosterOcrResult.fromMap(Map<String, dynamic>.from(payload));
      } else {
        throw UnsupportedError(
          'OCR รุ่นทดลองรองรับ Web และ iOS 17 ขึ้นไปเท่านั้น',
        );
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
    if (fingerprint == null || fileName == null || provenance == null || text.isEmpty) {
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
        imageProvenance: provenance,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layoutCandidate = _ocrResult == null
        ? null
        : RosterOcrLayoutCandidate.build(
            visualLines: _ocrResult!.visualLines,
          );
    return Scaffold(
      appBar: AppBar(title: const Text('Import ภาพตารางเวร')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'เลือกภาพตารางเวร แล้วลากกรอบคร็อปให้เหลือเฉพาะตาราง '
              'ระบบจะอ่านข้อความในเครื่องและให้แก้ไขก่อนส่งเข้าหน้าตรวจสอบ',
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
                    _working ? 'กำลังคร็อป/อ่านภาพ…' : 'เลือกจากคลังรูป',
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
