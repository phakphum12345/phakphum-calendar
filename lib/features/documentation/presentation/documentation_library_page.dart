import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../infrastructure/documentation_api_client.dart';
import 'safe_markdown_renderer.dart';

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
  final _folder = TextEditingController();
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _organizations = [];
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
    _folder.dispose();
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
      _documents = _scope == 'personal' || _organizationId != null
          ? await widget.apiClient.documents(
              scope: _scope,
              organizationId: _organizationId,
              folderPath: _folder.text.trim(),
              query: _search.text,
            )
          : [];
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
        folderPath: _folder.text.trim(),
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
        padding: const EdgeInsets.all(16),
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
              onSelectionChanged: (values) { setState(() => _scope = values.first); _load(); },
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
              onChanged: (value) { setState(() => _organizationId = value); _load(); },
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
          const SizedBox(height: 8),
          TextField(
            controller: _folder,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'โฟลเดอร์ (เช่น คู่มือ/เวร)',
              prefixIcon: const Icon(Icons.folder_outlined),
              suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.arrow_forward)),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          if (_canWrite)
            FilledButton.icon(
              onPressed: _busy ? null : _import,
              icon: const Icon(Icons.upload_file),
              label: const Text('นำเข้าไฟล์ .md'),
            ),
          if (!_canWrite && _scope == 'organization')
            const Text('สมาชิกอ่านได้ เจ้าของหรือผู้ดูแลจึงแก้ไขได้'),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
          if (!_busy && _documents.isEmpty && _error == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('ยังไม่มีเอกสารในตำแหน่งนี้'))),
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
