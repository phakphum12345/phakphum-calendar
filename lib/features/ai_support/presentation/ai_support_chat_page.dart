import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../excel_import/data/excel_reader_service.dart';
import '../../excel_import/data/pdf_roster_text_layer_extractor.dart';
import '../../excel_import/domain/import_file.dart';
import '../application/ai_support_local_assistant.dart';
import '../application/ai_support_ollama_client.dart';

import '../../ai_roster_analyzer/application/ai_roster_analyzer.dart';
import '../../ai_roster_analyzer/domain/roster_analysis_models.dart';

/// A safe, provider-neutral support chat shell.
///
/// Replies are local guidance only. This page does not call an AI service,
/// read roster data, save changes, or sync to Google Calendar.
class AiSupportChatPage extends StatefulWidget {
  const AiSupportChatPage({super.key});

  @override
  State<AiSupportChatPage> createState() => _AiSupportChatPageState();
}

class _AiSupportChatPageState extends State<AiSupportChatPage> {
  final _input = TextEditingController();
  final _scrollController = ScrollController();
  final _localAssistant = const AiSupportLocalAssistant();
  final _ollama = const AiSupportOllamaClient();
  bool _waiting = false;
  ({String name, String content})? _attachment;
  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      text:
          'สวัสดีครับ ผมคือ AI Support รุ่นทดลอง\n'
          'ตอนนี้ช่วยแนะนำขั้นตอนทั่วไปได้ ยังไม่ได้เชื่อมต่อ AI จริง '
          'และจะไม่แก้ไขหรือซิงก์ข้อมูลแทนคุณ',
      fromUser: false,
    ),
  ];

  static const _suggestions = [
    'ช่วยตรวจเวรที่อ่านไม่ครบ',
    'อธิบายรหัสเวร เช้า/บ่าย/ดึก',
    'ต้องตรวจอะไรก่อนซิงก์?',
    'นำเข้า Excel หรือ CSV',
  ];

  @override
  void initState() {
    super.initState();
    _ollama.warmUp();
  }

  @override
  void dispose() {
    _input.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? suggested]) async {
    final typed = (suggested ?? _input.text).trim();
    if ((typed.isEmpty && _attachment == null) || _waiting) return;
    final attachment = _attachment;
    final text = typed.isEmpty ? 'ช่วยสรุปไฟล์นี้ให้หน่อย' : typed;
    final tableAnalysis = attachment == null ? _analyzePastedTable(text) : null;
    setState(() {
      _messages.add(
        _ChatMessage(
          text: attachment == null ? text : '📎 ${attachment.name}\n$text',
          fromUser: true,
          promptText: attachment == null
              ? null
              : '$text\n\nเนื้อหาไฟล์ ${attachment.name}:\n${attachment.content}',
        ),
      );
      _attachment = null;
      _input.clear();
      _waiting = tableAnalysis == null;
    });
    _scrollToEnd();
    if (tableAnalysis != null) {
      setState(() {
        _messages.add(
          _ChatMessage(
            text: tableAnalysis,
            fromUser: false,
            sourceTitle: 'วิเคราะห์ CSV/TSV ในเครื่อง',
            sourcePath: 'docs/AI_SUPPORT_CHAT.md',
            knowledgeBaseVersion: AiSupportLocalAssistant.knowledgeBaseVersion,
          ),
        );
      });
      _scrollToEnd();
      return;
    }
    final history = <({String role, String content})>[
      for (final message
          in _messages.skip(1).toList().reversed.take(10).toList().reversed)
        (role: message.fromUser ? 'user' : 'assistant', content: message.text),
    ];
    final aiReply = await _ollama.ask(history);
    if (!mounted) return;
    final localAnswer = aiReply == null ? _localAssistant.answer(text) : null;
    setState(() {
      _waiting = false;
      _messages.add(
        _ChatMessage(
          text: aiReply ?? localAnswer!.text,
          fromUser: false,
          sourceTitle: aiReply == null
              ? localAnswer!.sourceTitle
              : 'AI ในเครื่อง (Ollama)',
          sourcePath: aiReply == null ? localAnswer!.sourcePath : _ollama.model,
          knowledgeBaseVersion: AiSupportLocalAssistant.knowledgeBaseVersion,
        ),
      );
    });
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'xlsx',
        'pdf',
        'docx',
        'pptx',
        'csv',
        'tsv',
        'txt',
        'md',
        'json',
        'log',
      ],
      withData: true,
    );
    final file = picked?.files.singleOrNull;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return;
    String content;
    try {
      content = switch (file.extension?.toLowerCase()) {
        'xlsx' => _xlsxToTsv(bytes, file.name),
        'pdf' => await _pdfToText(bytes, file.name),
        'docx' => _docxToText(bytes),
        'pptx' => _pptxToText(bytes),
        _ => utf8.decode(bytes, allowMalformed: true),
      };
    } catch (error) {
      content = '';
      debugPrint('AI attach failed (${file.name}): $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('อ่าน ${file.name} ไม่ได้: $error')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _attachment = content.trim().isEmpty
          ? null
          : (name: file.name, content: _truncate(content));
    });
    if (content.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'อ่านไฟล์นี้ไม่ได้ หรือเป็น PDF สแกนที่ไม่มีชั้นข้อความ',
          ),
        ),
      );
    }
  }

  String _truncate(String content) =>
      content.length <= 12000 ? content : content.substring(0, 12000);

  String _xlsxToTsv(List<int> bytes, String name) {
    final reader = ExcelReaderService();
    reader.openWorkbook(
      ImportFile(name: name, bytes: Uint8List.fromList(bytes)),
    );
    final buffer = StringBuffer();
    for (final sheet in reader.getWorksheets()) {
      buffer.writeln('ชีต: ${sheet.name}');
      for (final row in reader.readWorksheet(sheet).take(200)) {
        if (row.isEmpty) continue;
        buffer.writeln(
          row.cells.take(40).map((cell) => cell.displayValue).join('\t'),
        );
      }
      if (buffer.length > 12000) break;
    }
    return buffer.toString();
  }

  Future<String> _pdfToText(List<int> bytes, String name) async {
    final extraction = await const PdfrxPdfRosterTextLayerExtractor().extract(
      Uint8List.fromList(bytes),
      sourceName: name,
    );
    final buffer = StringBuffer();
    for (final page in extraction.pages) {
      buffer.writeln('--- หน้า ${page.pageIndex + 1} ---');
      buffer.writeln(page.fullText);
      if (buffer.length > 12000) break;
    }
    return buffer.toString();
  }

  String _xmlText(String xml, String tag) {
    final buffer = StringBuffer();
    for (final match in RegExp('<$tag[^>]*>([^<]*)</$tag>').allMatches(xml)) {
      buffer.write('${match.group(1)} ');
    }
    return buffer.toString();
  }

  String _docxToText(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    for (final entry in archive.files) {
      if (entry.name == 'word/document.xml') {
        final xml = utf8.decode(entry.content as List<int>);
        return _xmlText(xml, 'w:t').replaceAll(RegExp(r' +'), ' ');
      }
    }
    return '';
  }

  String _pptxToText(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final slides =
        archive.files
            .where(
              (entry) =>
                  RegExp(r'ppt/slides/slide\d+\.xml$').hasMatch(entry.name),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final buffer = StringBuffer();
    for (final slide in slides) {
      buffer.writeln(_xmlText(utf8.decode(slide.content as List<int>), 'a:t'));
    }
    return buffer.toString();
  }

  /// Analyze a pasted tabular roster locally; this never writes or syncs data.
  String? _analyzePastedTable(String text) {
    if (!text.contains('\n')) return null;
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trimRight())
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return null;

    final delimiter = lines.first.contains('\t') ? '\t' : ',';
    final columns = _splitDelimitedLine(
      lines.first,
      delimiter,
    ).map((value) => value.trim()).toList();
    if (columns.length < 2) return null;

    final rows = <Map<String, String>>[];
    for (final line in lines.skip(1)) {
      final values = _splitDelimitedLine(line, delimiter);
      if (values.every((value) => value.trim().isEmpty)) continue;
      rows.add({
        for (var index = 0; index < columns.length; index++)
          columns[index]: index < values.length ? values[index].trim() : '',
      });
    }
    if (rows.isEmpty) return null;

    final analysis = const AiRosterAnalyzer().analyzeFrames([
      RosterInputFrame(
        source: const RosterAnalysisSource(
          type: RosterAnalysisSourceType.pastedTable,
          name: 'ตารางที่วางใน AI Support',
        ),
        columns: columns,
        rows: rows,
      ),
    ]);
    final unknown = analysis.records
        .where((record) => record.kind == RosterDutyKind.unknown)
        .length;
    final lowConfidence = analysis.records
        .where((record) => record.confidence < 0.85)
        .length;
    final dateWarnings = analysis.records
        .where((record) => record.notes.any((note) => note.contains('วันที่')))
        .length;
    final warnings = <String>[
      ...analysis.warnings,
      if (unknown > 0) 'มีรายการที่ยังจำแนกประเภทเวรไม่ได้ $unknown รายการ',
      if (lowConfidence > 0)
        'มีรายการความเชื่อมั่นต่ำกว่า 85% จำนวน $lowConfidence รายการ',
      if (dateWarnings > 0)
        'มีรายการที่อ่านวันที่ไม่สำเร็จ $dateWarnings รายการ',
    ];

    return 'ผลตรวจตารางที่วาง (วิเคราะห์ในเครื่อง)\n'
        '• แถวข้อมูลที่ตรวจพบ: ${rows.length}\n'
        '• รายการที่วิเคราะห์ได้: ${analysis.records.length}\n'
        '• รายการที่ต้องตรวจเพิ่ม: ${warnings.length}\n'
        '${warnings.isEmpty ? 'ไม่พบคำเตือนจากการตรวจเบื้องต้น' : warnings.map((warning) => '• $warning').join('\n')}'
        '\n\nผลนี้เป็นเพียงการคัดกรองเบื้องต้น โปรดเทียบกับต้นฉบับก่อนบันทึก '
        'และไม่มีการแก้ไขหรือซิงก์ข้อมูล';
  }

  List<String> _splitDelimitedLine(String line, String delimiter) {
    final values = <String>[];
    final buffer = StringBuffer();
    var quoted = false;
    for (var index = 0; index < line.length; index++) {
      final char = line[index];
      if (char == '"') {
        if (quoted && index + 1 < line.length && line[index + 1] == '"') {
          buffer.write('"');
          index++;
        } else {
          quoted = !quoted;
        }
      } else if (!quoted && char == delimiter) {
        values.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    values.add(buffer.toString());
    return values;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            CircleAvatar(child: Icon(Icons.support_agent_outlined)),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AI Support'),
                  Text(
                    'ผู้ช่วยเรื่องปฏิทินเวร',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: colors.tertiaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'เชื่อม AI ในเครื่องผ่าน Ollama • ถ้าเปิด Ollama ไม่ได้จะใช้คำตอบในเครื่องแทน • ไม่มีการบันทึกหรือซิงก์อัตโนมัติ',
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final message in _messages)
                    Align(
                      alignment: message.fromUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 620),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: message.fromUser
                              ? colors.primaryContainer
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(message.text),
                            if (!message.fromUser &&
                                message.sourceTitle != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'อ้างอิง: ${message.sourceTitle} • ${message.sourcePath} • ฐานความรู้ ${message.knowledgeBaseVersion}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (_waiting)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                            SizedBox(width: 10),
                            Text('AI กำลังคิด...'),
                          ],
                        ),
                      ),
                    ),
                  if (_messages.length == 1) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'ลองถามเรื่องเหล่านี้',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final suggestion in _suggestions)
                          ActionChip(
                            label: Text(suggestion),
                            onPressed: () => _send(suggestion),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_attachment != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InputChip(
                        avatar: const Icon(Icons.attach_file, size: 18),
                        label: Text(_attachment!.name),
                        onDeleted: () => setState(() => _attachment = null),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton.filledTonal(
                        key: const Key('ai-support-attach'),
                        tooltip: 'เพิ่มไฟล์ Excel/PDF/Word/CSV',
                        onPressed: _waiting ? null : _pickFile,
                        icon: const Icon(Icons.add),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const Key('ai-support-input'),
                          controller: _input,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'พิมพ์คำถามเกี่ยวกับเวร...',
                            prefixIcon: Icon(Icons.chat_bubble_outline),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        key: const Key('ai-support-send'),
                        tooltip: 'ส่งข้อความ',
                        onPressed: _waiting ? null : _send,
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.fromUser,
    this.sourceTitle,
    this.sourcePath,
    this.knowledgeBaseVersion,
    this.promptText,
  });

  final String text;
  final String? promptText;
  final bool fromUser;
  final String? sourceTitle;
  final String? sourcePath;
  final String? knowledgeBaseVersion;
}
