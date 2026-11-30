import 'package:flutter/material.dart';

import '../../../shift_exchange/infrastructure/shift_transaction_api_client.dart';

/// Read-only view of immutable calculation snapshots and their correction links.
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
  final Map<String, Future<List<Map<String, dynamic>>>> _corrections = {};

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
    setState(() {
      _corrections.clear();
      _snapshots = _loadSnapshots();
    });
    await _snapshots;
  }

  Future<List<Map<String, dynamic>>> _loadCorrections(String snapshotId) =>
      _corrections.putIfAbsent(
        snapshotId,
        () => widget.apiClient.listShiftPayCalculationCorrections(snapshotId),
      );

  String _date(Object? value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return value?.toString() ?? 'ไม่ระบุเวลา';
    return parsed.toLocal().toString().substring(0, 16);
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
                    subtitle: Text('ดู Snapshot เดิมและรายการที่ใช้แทน โดยไม่แก้ไขข้อมูลย้อนหลัง'),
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
                    'ไม่สามารถโหลดประวัติได้: ${snapshot.error}',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  );
                }
                final records = snapshot.data ?? const [];
                if (records.isEmpty) return const Text('ยังไม่มีประวัติการคำนวณ');
                return Column(
                  children: [
                    for (final record in records)
                      ExpansionTile(
                        key: ValueKey(record['id']),
                        title: Text('Snapshot ${record['id']}'),
                        subtitle: Text(
                          '${record['mode'] ?? 'ไม่ระบุโหมด'} • ${_date(record['calculated_at'])}',
                        ),
                        children: [
                          ListTile(
                            dense: true,
                            title: const Text('ผลการคำนวณที่บันทึกไว้'),
                            subtitle: Text(
                              'แหล่งกฎ: ${record['source'] ?? 'ไม่ระบุ'} • เวอร์ชันเครื่องคำนวณ: ${record['engine_version'] ?? 'ไม่ระบุ'}',
                            ),
                          ),
                          FutureBuilder<List<Map<String, dynamic>>>(
                            future: _loadCorrections(record['id'].toString()),
                            builder: (context, history) {
                              if (history.connectionState == ConnectionState.waiting) {
                                return const LinearProgressIndicator();
                              }
                              if (history.hasError) {
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    'โหลดประวัติการแก้ไขไม่สำเร็จ: ${history.error}',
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
                                    ListTile(
                                      dense: true,
                                      leading: const Icon(Icons.swap_horiz),
                                      title: Text('แทนที่ด้วย ${link['replacement_snapshot_id']}'),
                                      subtitle: Text(
                                        '${link['reason'] ?? 'ไม่ระบุเหตุผล'}\n${_date(link['created_at'])}',
                                      ),
                                      isThreeLine: true,
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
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
