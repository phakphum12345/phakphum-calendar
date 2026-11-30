import 'package:flutter/material.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';

/// Read-only view of immutable calculation snapshots and their correction chains.
class ShiftPayCalculationHistoryCard extends StatefulWidget {
  const ShiftPayCalculationHistoryCard({super.key, required this.apiClient});

  final ShiftTransactionApiClient apiClient;

  @override
  State<ShiftPayCalculationHistoryCard> createState() =>
      _ShiftPayCalculationHistoryCardState();
}

class _ShiftPayCalculationHistoryCardState
    extends State<ShiftPayCalculationHistoryCard> {
  late Future<List<Map<String, dynamic>>> _snapshots;

  @override
  void initState() {
    super.initState();
    _snapshots = _loadSnapshots();
  }

  Future<List<Map<String, dynamic>>> _loadSnapshots() =>
      widget.apiClient.isConfigured
          ? widget.apiClient.listShiftPayCalculationSnapshots()
          : Future.value(const <Map<String, dynamic>>[]);

  Future<void> _refresh() async {
    setState(() => _snapshots = _loadSnapshots());
    await _snapshots;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.apiClient.isConfigured) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.history)),
          title: Text('ประวัติการคำนวณและการแก้ไข'),
          subtitle: Text('เชื่อมต่อ Backend เพื่อดูประวัติ Snapshot'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(child: Icon(Icons.history)),
                    title: Text('ประวัติการคำนวณและการแก้ไข'),
                    subtitle: Text(
                      'ไล่ดู Snapshot ต้นฉบับและรายการแก้ไขต่อเนื่องได้ โดยไม่เปลี่ยนข้อมูลย้อนหลัง',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'โหลดประวัติใหม่',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _snapshots,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return Text(
                    'ไม่สามารถโหลดประวัติได้: \${snapshot.error}',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  );
                }
                final records = snapshot.data ?? const [];
                if (records.isEmpty) {
                  return const Text('ยังไม่มีประวัติการคำนวณ');
                }
                return Column(
                  children: [
                    for (final record in records)
                      _ShiftPayCorrectionChainNode(
                        key: ValueKey('root-\${record['id']}'),
                        apiClient: widget.apiClient,
                        snapshot: record,
                        visitedSnapshotIds: {record['id'].toString()},
                        root: true,
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Each node loads only its own adjacent correction links when expanded.
/// This keeps long chains lazy and prevents an unbounded eager request fan-out.
class _ShiftPayCorrectionChainNode extends StatefulWidget {
  const _ShiftPayCorrectionChainNode({
    super.key,
    required this.apiClient,
    required this.snapshot,
    required this.visitedSnapshotIds,
    this.root = false,
  });

  final ShiftTransactionApiClient apiClient;
  final Map<String, dynamic> snapshot;
  final Set<String> visitedSnapshotIds;
  final bool root;

  @override
  State<_ShiftPayCorrectionChainNode> createState() =>
      _ShiftPayCorrectionChainNodeState();
}

class _ShiftPayCorrectionChainNodeState
    extends State<_ShiftPayCorrectionChainNode> {
  Future<List<Map<String, dynamic>>>? _corrections;

  @override
  void initState() {
    super.initState();
    if (widget.root) {
      final id = widget.snapshot['id']?.toString() ?? '';
      _corrections = widget.apiClient.listShiftPayCalculationCorrections(id);
    }
  }

  String _date(Object? value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return value?.toString() ?? 'ไม่ระบุเวลา';
    return parsed.toLocal().toString().substring(0, 16);
  }

  void _loadIfNeeded(bool expanded) {
    if (!expanded || _corrections != null) return;
    final id = widget.snapshot['id']?.toString() ?? '';
    setState(() {
      _corrections = widget.apiClient.listShiftPayCalculationCorrections(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.snapshot['id']?.toString() ?? 'ไม่ระบุ';
    final mode = widget.snapshot['mode']?.toString() ?? 'ไม่ระบุโหมด';
    final calculatedAt = _date(widget.snapshot['calculated_at']);

    return ExpansionTile(
      key: ValueKey('correction-node-$id'),
      initiallyExpanded: widget.root,
      onExpansionChanged: _loadIfNeeded,
      leading: const Icon(Icons.receipt_long),
      title: Text('Snapshot $id'),
      subtitle: Text('$mode • $calculatedAt'),
      children: [
        ListTile(
          dense: true,
          title: const Text('ผลการคำนวณที่บันทึกไว้'),
          subtitle: Text(
            'แหล่งกฎ: \${widget.snapshot['source'] ?? 'ไม่ระบุ'} • '
            'เวอร์ชันเครื่องคำนวณ: \${widget.snapshot['engine_version'] ?? 'ไม่ระบุ'}',
          ),
        ),
        if (_corrections == null)
          const ListTile(
            dense: true,
            leading: Icon(Icons.account_tree_outlined),
            title: Text('ขยาย Snapshot เพื่อโหลดเส้นทางการแก้ไข'),
          )
        else
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _corrections,
            builder: (context, history) {
              if (history.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (history.hasError) {
                return ListTile(
                  dense: true,
                  title: Text(
                    'โหลดประวัติการแก้ไขไม่สำเร็จ: \${history.error}',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                );
              }
              final links = history.data ?? const [];
              if (links.isEmpty) {
                return const ListTile(
                  dense: true,
                  leading: Icon(Icons.check_circle_outline),
                  title: Text('ยังไม่มีรายการแก้ไข Snapshot นี้'),
                );
              }
              return Column(
                children: [
                  for (final link in links)
                    _buildAdjacentCorrection(context, link, id),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _buildAdjacentCorrection(
    BuildContext context,
    Map<String, dynamic> link,
    String currentSnapshotId,
  ) {
    final isOriginal = link['original_snapshot_id']?.toString() ==
        currentSnapshotId;
    final adjacentId = (isOriginal
            ? link['replacement_snapshot_id']
            : link['original_snapshot_id'])
        ?.toString();
    final adjacentSnapshot = isOriginal
        ? link['replacement']
        : link['original'];
    final direction = isOriginal ? 'แทนที่ด้วย' : 'ถูกแทนที่จาก';
    final reason = link['reason']?.toString() ?? 'ไม่ระบุเหตุผล';
    final createdAt = _date(link['created_at']);

    if (adjacentId == null ||
        adjacentSnapshot is! Map ||
        widget.visitedSnapshotIds.contains(adjacentId)) {
      return ListTile(
        dense: true,
        leading: const Icon(Icons.link),
        title: Text('$direction Snapshot \${adjacentId ?? 'ไม่ระบุ'}'),
        subtitle: Text('$reason\n$createdAt'),
        isThreeLine: true,
      );
    }

    final normalizedSnapshot = adjacentSnapshot.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    return ExpansionTile(
      key: ValueKey('correction-edge-\${link['id']}-$currentSnapshotId'),
      leading: const Icon(Icons.swap_horiz),
      title: Text('$direction Snapshot $adjacentId'),
      subtitle: Text('$reason\n$createdAt'),
      isThreeLine: true,
      children: [
        _ShiftPayCorrectionChainNode(
          apiClient: widget.apiClient,
          snapshot: Map<String, dynamic>.from(normalizedSnapshot),
          visitedSnapshotIds: {
            ...widget.visitedSnapshotIds,
            adjacentId,
          },
        ),
      ],
    );
  }
}
