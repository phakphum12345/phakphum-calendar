import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

import '../infrastructure/documentation_api_client.dart';
import 'safe_markdown_renderer.dart';
import '../../../ui/workspace_layout_breakpoints.dart';

class DocumentationLibraryPage extends StatefulWidget {
  const DocumentationLibraryPage({super.key, required this.apiClient, required this.organizationMode, this.active = true});
  final DocumentationApiClient apiClient;
  final bool organizationMode;
  final bool active;

  @override
  State<DocumentationLibraryPage> createState() => _DocumentationLibraryPageState();
}

class _DocumentationLibraryPageState extends State<DocumentationLibraryPage> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _folders = [];
  List<Map<String, dynamic>> _allFolders = [];
  List<Map<String, dynamic>> _organizations = [];
  final List<Map<String, dynamic>> _folderStack = [];

  String? get _currentFolderId => _folderStack.isEmpty ? null : _folderStack.last['id']?.toString();
  String get _currentFolderPath => _folderStack.map((folder) => folder['name'].toString()).join('/');
  String _scope = 'personal';
  String? _organizationId;
  bool _busy = false;
  String? _error;

  bool get _canWrite {
    if (_scope == 'personal') return true;
    final matches = _organizations.where((o) => o['id']?.toString() == _organizationId);
    return matches.isNotEmpty && const {'owner', 'admin'}.contains(matches.first['role']);
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant DocumentationLibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!widget.apiClient.isConfigured) {
      setState(() => _error = 'ยังไม่ได้ตั้งค่า ORGANIZATION_API_BASE_URL');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      if (widget.organizationMode) {
        _organizations = await widget.apiClient.organizations();
        if (_organizationId == null || !_organizations.any((o) => o['id']?.toString() == _organizationId)) {
          _organizationId = _organizations.isEmpty ? null : _organizations.first['id']?.toString();
        }
      }
      if (_scope == 'personal' || _organizationId != null) {
        final organizationId = _scope == 'organization' ? _organizationId : null;
        _allFolders = await widget.apiClient.folders(
          scope: _scope,
          organizationId: organizationId,
        );
        final tree = await widget.apiClient.folderTree(
          scope: _scope,
          organizationId: organizationId,
          parentId: _currentFolderId,
          query: _search.text,
        );
        _folders = _maps(tree['folders']);
        _documents = _maps(tree['documents']);
      } else {
        _allFolders = [];
        _folders = [];
        _documents = [];
      }
    } on DocumentationApiException catch (e) {
      _error = e.message;
    } on Object catch (e) {
      _error = 'โหลดเอกสารไม่สำเร็จ: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _import() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['md'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.length > 2 * 1024 * 1024) {
      _message('อ่านไฟล์ไม่ได้หรือไฟล์มีขนาดเกิน 2 MiB');
      return;
    }
    String content;
    try {
      content = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      _message('ไฟล์ต้องเป็น UTF-8 ที่ถูกต้อง');
      return;
    }
    if (content.trim().isEmpty) {
      _message('ไฟล์ Markdown ว่างเปล่า');
      return;
    }
    final heading = RegExp(r'^#\s+(.+)$', multiLine: true).firstMatch(content);
    final title = heading?.group(1)?.trim() ??
        file.name.replaceFirst(RegExp(r'\.md$', caseSensitive: false), '');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('นำเข้า ${file.name}'),
        content: SizedBox(
          width: 640,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ชื่อเอกสาร: $title'),
            Text('ขนาด: ${bytes.length} bytes'),
            const SizedBox(height: 8),
            const Text('ตัวอย่าง Markdown (แสดงผลแบบปลอดภัย ไม่ประมวลผล HTML)'),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(child: SafeMarkdownRenderer(markdown: content)),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('นำเข้า')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.apiClient.create(
        title: title,
        filename: file.name,
        content: content,
        folderPath: _currentFolderPath,
        scope: _scope,
        organizationId: _scope == 'organization' ? _organizationId : null,
      );
      _message('นำเข้าเอกสารสำเร็จ');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('นำเข้าไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, dynamic>> _maps(Object? value) {
    if (value is! List) return [];
    return value.whereType<Map>().map(
      (item) => item.map((key, value) => MapEntry(key.toString(), value)),
    ).toList();
  }

  Map<String, dynamic>? _folderById(String id) {
    for (final folder in _allFolders) {
      if (folder['id']?.toString() == id) return folder;
    }
    return null;
  }

  bool _isDescendantOf(String candidateId, String folderId) {
    var current = _folderById(candidateId);
    while (current != null && current['parent_id'] != null) {
      final parentId = current['parent_id'].toString();
      if (parentId == folderId) return true;
      current = _folderById(parentId);
    }
    return false;
  }

  Future<void> _enterFolder(Map<String, dynamic> folder) async {
    setState(() => _folderStack.add(folder));
    await _load();
  }

  Future<void> _goToRoot() async {
    setState(_folderStack.clear);
    await _load();
  }

  Future<void> _goToBreadcrumb(int index) async {
    setState(() => _folderStack.removeRange(index + 1, _folderStack.length));
    await _load();
  }

  Future<void> _exportBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final backup = await widget.apiClient.exportBackup(
        scope: _scope,
        organizationId: _scope == 'organization' ? _organizationId : null,
      );
      final bytes = Uint8List.fromList(
        utf8.encode(JsonEncoder.withIndent('  ').convert(backup)),
      );
      final timestamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
      await FileSaver.instance.saveFile(
        name: 'phakphum-documentation-backup-$timestamp',
        bytes: bytes,
        fileExtension: 'json',
        mimeType: MimeType.text,
      );
      _message('ส่งออกข้อมูลสำรองแล้ว');
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('ส่งออกข้อมูลสำรองไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) {
        _message('อ่านไฟล์ข้อมูลสำรองไม่ได้');
        return;
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        _message('รูปแบบไฟล์ข้อมูลสำรองไม่ถูกต้อง');
        return;
      }
      final backup = decoded.map((key, value) => MapEntry(key.toString(), value));
      final manifest = backup['manifest'];
      if (manifest is! Map || manifest['format'] != 'phakphum.documentation.backup') {
        _message('ไฟล์นี้ไม่ใช่ข้อมูลสำรองเอกสารของ Phakphum Calendar');
        return;
      }

      // The server validates ownership, schema, checksums, encryption and
      // current-record conflicts before the user is asked to apply anything.
      final preview = await widget.apiClient.previewBackup(backup: backup);
      if (preview['status'] != 'preview') {
        throw const FormatException('เซิร์ฟเวอร์ไม่ได้ส่งผลตรวจสอบข้อมูลสำรอง');
      }
      if (preview['payload_sha256'] != manifest['payload_sha256']) {
        throw const FormatException('ผลตรวจสอบไม่ตรงกับไฟล์ข้อมูลสำรองที่เลือก');
      }
      final previewCounts = preview['counts'];
      final inserted = previewCounts is Map ? previewCounts['inserted'] : null;
      final skipped = previewCounts is Map ? previewCounts['skipped'] : null;
      String describeCounts(Object? value) {
        if (value is! Map || value.isEmpty) return 'ไม่มีรายการ';
        return value.entries
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('\n');
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ตรวจสอบข้อมูลสำรองก่อนกู้คืน'),
          content: Text(
            'รายการที่จะเพิ่ม:\n${describeCounts(inserted)}\n\n'
            'รายการเดิมที่ตรงกันและจะข้าม:\n${describeCounts(skipped)}\n\n'
            'ระบบตรวจสอบ scope, checksum, encryption และความขัดแย้งแล้ว '
            'จะไม่เขียนทับรายการที่แตกต่างกัน หากข้อมูลเปลี่ยนหลังการตรวจสอบ '
            'ระบบจะตรวจซ้ำและยกเลิกการกู้คืนเมื่อพบ Conflict\n\n'
            'ต้องใช้ Application Encryption Key เดิมเพื่อถอดรหัส Revision',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ยืนยันและกู้คืน')),
          ],
        ),
      );
      if (confirmed != true) return;
      final result = await widget.apiClient.restoreBackup(backup: backup);
      final resultCounts = result['counts'];
      _message('กู้คืนข้อมูลสำรองแล้ว: $resultCounts');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on FormatException catch (e) {
      _message('ไฟล์ข้อมูลสำรองไม่ถูกต้อง: $e');
    } on Object catch (e) {
      _message('กู้คืนข้อมูลสำรองไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createFolder() async {
    final name = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('สร้างโฟลเดอร์'),
        content: TextField(
          controller: name,
          autofocus: true,
          maxLength: 128,
          decoration: const InputDecoration(labelText: 'ชื่อโฟลเดอร์'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(context, name.text.trim()), child: const Text('สร้าง')),
        ],
      ),
    );
    name.dispose();
    if (value == null || value.isEmpty) return;
    try {
      await widget.apiClient.createFolder(
        name: value,
        parentId: _currentFolderId,
        scope: _scope,
        organizationId: _scope == 'organization' ? _organizationId : null,
      );
      _message('สร้างโฟลเดอร์แล้ว');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('สร้างโฟลเดอร์ไม่สำเร็จ: $e');
    }
  }

  Future<void> _editFolder(Map<String, dynamic> folder) async {
    final name = TextEditingController(text: folder['name']?.toString() ?? '');
    final folderId = folder['id'].toString();
    final options = _allFolders.where((item) {
      final id = item['id']?.toString();
      return id != folderId && !_isDescendantOf(id ?? '', folderId);
    }).toList();
    String? parentId = folder['parent_id']?.toString();
    final result = await showDialog<(String, String?)?>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('เปลี่ยนชื่อหรือย้ายโฟลเดอร์'),
          content: SizedBox(
            width: 480,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: name,
                autofocus: true,
                maxLength: 128,
                decoration: const InputDecoration(labelText: 'ชื่อโฟลเดอร์'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: parentId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'ตำแหน่งปลายทาง'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('โฟลเดอร์หลัก')),
                  for (final item in options)
                    DropdownMenuItem<String?>(
                      value: item['id']?.toString(),
                      child: Text(item['path']?.toString() ?? item['name']?.toString() ?? ''),
                    ),
                ],
                onChanged: (value) => setDialogState(() => parentId = value),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
            FilledButton(
              onPressed: () => Navigator.pop(context, (name.text.trim(), parentId)),
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    if (result == null || result.$1.isEmpty) return;
    try {
      await widget.apiClient.updateFolder(
        id: folderId,
        expectedVersion: (folder['version'] as num).toInt(),
        name: result.$1,
        parentId: result.$2,
      );
      setState(_folderStack.clear);
      _message('บันทึกตำแหน่งโฟลเดอร์แล้ว');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('แก้ไขโฟลเดอร์ไม่สำเร็จ: $e');
    }
  }

  Future<void> _deleteFolder(Map<String, dynamic> folder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ลบโฟลเดอร์นี้หรือไม่'),
        content: Text('ลบ ${folder['path']}? ต้องไม่มีเอกสารหรือโฟลเดอร์ย่อย'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ลบ')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.apiClient.deleteFolder(
        id: folder['id'].toString(),
        expectedVersion: (folder['version'] as num).toInt(),
      );
      _message('ลบโฟลเดอร์แล้ว');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('ลบโฟลเดอร์ไม่สำเร็จ: $e');
    }
  }

  Future<void> _folderActivity(Map<String, dynamic> folder) async {
    try {
      final events = await widget.apiClient.folderActivity(folder['id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('กิจกรรม: ${folder['name']}'),
          content: SizedBox(
            width: 480,
            child: events.isEmpty
                ? const Text('ยังไม่มีประวัติกิจกรรม')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final event in events)
                        ListTile(
                          title: Text(event['action']?.toString() ?? 'activity'),
                          subtitle: Text(event['created_at']?.toString() ?? ''),
                        ),
                    ],
                  ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด'))],
        ),
      );
    } on DocumentationApiException catch (e) {
      _message(e.message);
    }
  }

  Future<void> _open(Map<String, dynamic> summary) async {
    try {
      final document = await widget.apiClient.document(summary['id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(document['title']?.toString() ?? 'เอกสาร'),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: SafeMarkdownRenderer(markdown: document['content']?.toString() ?? ''),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด')),
            TextButton(onPressed: () { Navigator.pop(context); _history(document); }, child: const Text('ประวัติ')),
            TextButton(onPressed: () { Navigator.pop(context); _activity(document); }, child: const Text('ประวัติกิจกรรม')),
            if (_canWrite) TextButton(onPressed: () { Navigator.pop(context); _edit(document); }, child: const Text('แก้ไข')),
            if (_canWrite) TextButton(onPressed: () { Navigator.pop(context); _delete(document); }, child: const Text('ลบ')),
          ],
        ),
      );
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('เปิดเอกสารไม่สำเร็จ: $e');
    }
  }

  Future<void> _edit(Map<String, dynamic> document) async {
    final title = TextEditingController(text: document['title']?.toString() ?? '');
    final content = TextEditingController(text: document['content']?.toString() ?? '');
    final result = await showDialog<(String, String)?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('แก้ไข Markdown'),
        content: SizedBox(
          width: 680,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'ชื่อเอกสาร')),
            const SizedBox(height: 10),
            SizedBox(
              height: 340,
              child: TextField(
                controller: content,
                expands: true,
                minLines: null,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: const InputDecoration(labelText: 'Markdown', border: OutlineInputBorder()),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(context, (title.text.trim(), content.text)), child: const Text('บันทึกฉบับใหม่')),
        ],
      ),
    );
    title.dispose();
    content.dispose();
    if (result == null) return;
    try {
      await widget.apiClient.update(
        id: document['id'].toString(),
        expectedRevision: document['revision'].toString(),
        title: result.$1,
        content: result.$2,
      );
      _message('บันทึกฉบับใหม่แล้ว');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('บันทึกไม่สำเร็จ: $e');
    }
  }

  Future<void> _activity(Map<String, dynamic> document) async {
    try {
      final events = await widget.apiClient.activity(document['id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ประวัติกิจกรรม'),
          content: SizedBox(
            width: 520,
            child: events.isEmpty
                ? const Text('ยังไม่มีประวัติกิจกรรม')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final event in events)
                        ListTile(
                          leading: const Icon(Icons.history),
                          title: Text(event['action']?.toString() ?? 'activity'),
                          subtitle: Text([
                            if (event['actor_user_id'] != null)
                              'ผู้กระทำ: ${event['actor_user_id']}',
                            if (event['created_at'] != null)
                              event['created_at'].toString(),
                            if (event['request_id'] != null)
                              'Request ID: ${event['request_id']}',
                          ].join('\n')),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ปิด'),
            ),
          ],
        ),
      );
    } on DocumentationApiException catch (e) {
      _message(e.message);
    } on Object catch (e) {
      _message('โหลดประวัติกิจกรรมไม่สำเร็จ: $e');
    }
  }

  Future<void> _history(Map<String, dynamic> document) async {
    try {
      final revisions = await widget.apiClient.revisions(document['id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ประวัติฉบับ'),
          content: SizedBox(
            width: 460,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final revision in revisions)
                  ListTile(
                    title: Text("ฉบับที่ ${revision['revision_number']}"),
                    subtitle: Text(revision['created_at']?.toString() ?? ''),
                    trailing: _canWrite ? IconButton(
                      tooltip: 'กู้คืนเป็นฉบับใหม่',
                      icon: const Icon(Icons.restore),
                      onPressed: () { Navigator.pop(context); _restore(document, revision); },
                    ) : null,
                  ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด'))],
        ),
      );
    } on DocumentationApiException catch (e) {
      _message(e.message);
    }
  }

  Future<void> _restore(Map<String, dynamic> document, Map<String, dynamic> revision) async {
    try {
      await widget.apiClient.restore(
        id: document['id'].toString(),
        expectedRevision: document['revision'].toString(),
        targetRevisionId: revision['id'].toString(),
      );
      _message('กู้คืนเป็นฉบับใหม่แล้ว');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    }
  }

  Future<void> _delete(Map<String, dynamic> document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ลบเอกสารนี้หรือไม่'),
        content: Text("ลบ ${document['filename']} ?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ลบ')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.apiClient.delete(
        id: document['id'].toString(),
        expectedRevision: document['revision'].toString(),
      );
      _message('ลบเอกสารแล้ว');
      await _load();
    } on DocumentationApiException catch (e) {
      _message(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _organizations.where((o) => o['id']?.toString() == _organizationId);
    final role = selected.isEmpty ? '' : selected.first['role']?.toString() ?? '';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.all(
          WorkspaceLayoutBreakpoints.contentPadding(
            MediaQuery.sizeOf(context).width,
          ),
        ),
        children: [
          Row(children: [
            const Expanded(child: Text('คลังเอกสาร Markdown', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
            IconButton(onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'รีเฟรช'),
          ]),
          if (widget.organizationMode)
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'personal', label: Text('ส่วนตัว'), icon: Icon(Icons.person_outline)),
                ButtonSegment(value: 'organization', label: Text('หน่วยงาน'), icon: Icon(Icons.groups_outlined)),
              ],
              selected: {_scope},
              onSelectionChanged: (values) { setState(() { _scope = values.first; _folderStack.clear(); }); _load(); },
            ),
          if (_scope == 'organization' && widget.organizationMode) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _organizationId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'หน่วยงาน', border: OutlineInputBorder()),
              items: [
                for (final org in _organizations)
                  DropdownMenuItem(value: org['id']?.toString(), child: Text(org['name']?.toString() ?? '')),
              ],
              onChanged: (value) { setState(() { _organizationId = value; _folderStack.clear(); }); _load(); },
            ),
            if (role.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('สิทธิ์: $role')),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'ค้นหาเอกสาร',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.arrow_forward)),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _folderStack.isEmpty ? null : _goToRoot,
                icon: const Icon(Icons.home_outlined),
                label: const Text('คลังเอกสาร'),
              ),
              for (var i = 0; i < _folderStack.length; i++)
                TextButton(
                  onPressed: () => _goToBreadcrumb(i),
                  child: Text(_folderStack[i]['name']?.toString() ?? ''),
                ),
            ],
          ),
          if (_folderStack.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : () async {
                  setState(() => _folderStack.removeLast());
                  await _load();
                },
                icon: const Icon(Icons.arrow_upward),
                label: const Text('ย้อนกลับหนึ่งระดับ'),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _exportBackup,
                icon: const Icon(Icons.download_outlined),
                label: const Text('ส่งออกข้อมูลสำรอง'),
              ),
              if (_canWrite)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _restoreBackup,
                  icon: const Icon(Icons.settings_backup_restore),
                  label: const Text('กู้คืนข้อมูลสำรอง'),
                ),
              if (_canWrite)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _createFolder,
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('สร้างโฟลเดอร์'),
                ),
              if (_canWrite)
                FilledButton.icon(
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('นำเข้าไฟล์ .md'),
                ),
            ],
          ),
          if (!_canWrite && _scope == 'organization')
            const Text('สมาชิกอ่านได้ เจ้าของหรือผู้ดูแลจึงแก้ไขได้'),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
          if (!_busy && _folders.isEmpty && _documents.isEmpty && _error == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('ยังไม่มีโฟลเดอร์หรือเอกสารในตำแหน่งนี้'))),
          for (final folder in _folders)
            Card(
              child: ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(folder['name']?.toString() ?? ''),
                subtitle: Text(folder['path']?.toString() ?? ''),
                trailing: _canWrite
                    ? PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'edit') _editFolder(folder);
                          if (action == 'activity') _folderActivity(folder);
                          if (action == 'delete') _deleteFolder(folder);
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'edit', child: Text('เปลี่ยนชื่อ / ย้าย')),
                          PopupMenuItem(value: 'activity', child: Text('ประวัติกิจกรรม')),
                          PopupMenuItem(value: 'delete', child: Text('ลบโฟลเดอร์')),
                        ],
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _busy ? null : () => _enterFolder(folder),
              ),
            ),
          for (final document in _documents)
            Card(
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(document['title']?.toString() ?? document['filename']?.toString() ?? ''),
                subtitle: Text(
                  "${document['folder_path'] ?? ''} • ${document['filename'] ?? ''} • v${document['revision_number'] ?? '0'}",
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _busy ? null : () => _open(document),
              ),
            ),
          const SizedBox(height: 12),
          const Text('ตัวอย่างเอกสารแสดงผ่าน Safe Markdown Renderer โดยไม่ประมวลผล HTML หรือโหลดเนื้อหาภายนอก', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
