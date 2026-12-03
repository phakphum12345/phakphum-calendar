import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

class CroppedImageRosterCapture {
  const CroppedImageRosterCapture({
    required this.text,
    required this.sourceFingerprint,
    required this.sourceFileName,
  });

  final String text;
  final String sourceFingerprint;
  final String sourceFileName;
}

/// Selects, crops and locally recognizes a roster screenshot.
///
/// The OCR output remains editable. The caller receives text and a fingerprint
/// only; this page never writes a Schedule or changes the source image.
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
  String? _error;
  bool _working = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickCropAndRecognize() async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
      _croppedBytes = null;
      _sourceFingerprint = null;
      _sourceFileName = null;
      _textController.clear();
    });
    try {
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.iOS) {
        throw UnsupportedError(
          'รุ่นทดลองนี้รองรับ OCR ภาษาไทยบนเว็บ และ iPhone/iPad เท่านั้น',
        );
      }
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (picked == null || !mounted) return;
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
      setState(() {
        _croppedBytes = bytes;
        _sourceFingerprint = 'sha256:\${sha256.convert(bytes)}';
        _sourceFileName = picked.name;
      });

      final config = OCRConfig(
        language: kIsWeb ? 'tha+eng' : 'th-TH',
        engine: kIsWeb ? OCREngine.tesseract : OCREngine.vision,
        tessDataPath: kIsWeb
            ? 'https://tessdata.projectnaptha.com/4.0.0'
            : null,
        options: const {
          'preserve_interword_spaces': '1',
          'tessedit_pageseg_mode': '6',
        },
      );
      final recognized = await TesseractOcr.extractText(
        cropped.path,
        config: config,
      );
      if (!mounted) return;
      _textController.text = recognized.trim();
      if (recognized.trim().isEmpty) {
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
    if (fingerprint == null || fileName == null || text.isEmpty) {
      setState(() => _error = 'กรุณาเลือกภาพ คร็อป และตรวจข้อความ OCR ก่อน');
      return;
    }
    Navigator.of(context).pop(
      CroppedImageRosterCapture(
        text: text,
        sourceFingerprint: fingerprint,
        sourceFileName: fileName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
            FilledButton.icon(
              onPressed: _working ? null : _pickCropAndRecognize,
              icon: _working
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.crop),
              label: Text(_working ? 'กำลังคร็อป/อ่านภาพ…' : 'เลือกรูปและคร็อปตาราง'),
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
                      'หนึ่งแถวต่อพนักงาน ใช้ | หรือ Tab คั่นคอลัมน์ '
                      'หัววันที่ต้องเป็นวันที่เต็ม เช่น 01/12/2569',
                  alignLabelWithHint: true,
                ),
              ),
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
              'ข้อจำกัดรุ่นทดลอง: รองรับตารางแบบพนักงานอยู่แต่ละแถว '
              'และวันที่อยู่ตามคอลัมน์ โดยต้องมีวันที่เต็มในหัวตาราง '
              'ระบบไม่เดารหัสเวรหรือเวลา และยังไม่บันทึก Schedule ในหน้านี้',
            ),
          ],
        ),
      ),
    );
  }
}
