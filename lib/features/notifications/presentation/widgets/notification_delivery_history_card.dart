import 'package:flutter/material.dart';

import '../../../../services/web_push_subscription_client.dart';

class NotificationDeliveryHistoryCard extends StatefulWidget {
  const NotificationDeliveryHistoryCard({
    required this.client,
    super.key,
  });

  final WebPushSubscriptionClient client;

  @override
  State<NotificationDeliveryHistoryCard> createState() =>
      _NotificationDeliveryHistoryCardState();
}

class _NotificationDeliveryHistoryCardState
    extends State<NotificationDeliveryHistoryCard> {
  WebPushDeliveryHistoryPage? _page;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.client.isApiConfigured) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load({bool append = false}) async {
    if (_loadingMore || (_loading && _page != null)) return;
    final nextPage = append ? (_page?.currentPage ?? 0) + 1 : 1;
    setState(() {
      _loading = !append;
      _loadingMore = append;
      _error = null;
    });

    try {
      final result = await widget.client.fetchDeliveryHistory(
        page: nextPage,
      );
      if (!mounted) return;
      setState(() {
        if (append && _page != null) {
          _page = WebPushDeliveryHistoryPage(
            items: List.unmodifiable([..._page!.items, ...result.items]),
            currentPage: result.currentPage,
            hasMore: result.hasMore,
            perPage: result.perPage,
            total: result.total,
          );
        } else {
          _page = result;
        }
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Bad state: ', '');
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  String _statusLabel(String status) => switch (status) {
    'sent' => 'ผู้ให้บริการ Push รับคำขอแล้ว',
    'suppressed' => 'ปิดตามการตั้งค่าของผู้ใช้',
    'pending' => 'รอส่ง',
    'processing' => 'กำลังส่ง',
    'no_subscriptions' => 'ไม่มีอุปกรณ์ที่ลงทะเบียน',
    'dead_letter' => 'หยุดส่งหลังครบจำนวนครั้งที่ลอง',
    _ => status,
  };

  IconData _statusIcon(String status) => switch (status) {
    'sent' => Icons.cloud_done_outlined,
    'suppressed' => Icons.notifications_off_outlined,
    'pending' => Icons.schedule_outlined,
    'processing' => Icons.sync_outlined,
    'no_subscriptions' => Icons.devices_other_outlined,
    'dead_letter' => Icons.error_outline,
    _ => Icons.notifications_outlined,
  };

  String _formatDate(DateTime value) {
    final date = value.toLocal();
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'ประวัติการส่งแจ้งเตือน',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'โหลดประวัติอีกครั้ง',
                  onPressed:
                      _loading || _loadingMore || !widget.client.isApiConfigured
                          ? null
                          : _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (!widget.client.isApiConfigured)
              const Text(
                'ประวัติการส่งต้องใช้ Organization Backend และบัญชีที่ลงชื่อเข้าใช้',
              )
            else if (_loading && _page == null)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null && _page == null)
              Text(
                'โหลดประวัติไม่สำเร็จ: $_error',
                style: TextStyle(color: theme.colorScheme.error),
              )
            else if (_page?.items.isEmpty ?? true)
              const Text('ยังไม่มีประวัติการส่งแจ้งเตือน')
            else ...[
              for (final item in _page!.items)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: Icon(
                    _statusIcon(item.status),
                    color: item.status == 'dead_letter'
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
                  title: Text(item.title),
                  subtitle: Text(
                    '${_statusLabel(item.status)} • ${_formatDate(item.createdAt)}',
                  ),
                  children: [
                    if (item.body != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(item.body!),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'จำนวนครั้งที่ลองส่ง: ${item.attempts}',
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'ผู้ให้บริการ Push ตอบรับ '
                        '${item.deliverySummary['sent'] ?? 0}/'
                        '${item.deliverySummary['total'] ?? 0} อุปกรณ์',
                      ),
                    ),
                    if (item.lastErrorCode != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'รหัสข้อผิดพลาด: ${item.lastErrorCode}',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                  ],
                ),
              if (_page!.hasMore)
                Align(
                  alignment: Alignment.center,
                  child: TextButton.icon(
                    onPressed: _loadingMore ? null : () => _load(append: true),
                    icon: _loadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                    label: const Text('โหลดรายการเก่าเพิ่มเติม'),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              'สถานะ “ผู้ให้บริการ Push รับคำขอแล้ว” ไม่ได้ยืนยันว่าอุปกรณ์แสดงการแจ้งเตือนแล้ว',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
