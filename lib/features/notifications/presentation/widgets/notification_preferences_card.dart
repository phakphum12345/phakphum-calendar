import 'package:flutter/material.dart';

import '../../../../services/web_push_subscription_client.dart';

class NotificationPreferencesCard extends StatefulWidget {
  const NotificationPreferencesCard({
    required this.client,
    super.key,
  });

  final WebPushSubscriptionClient client;

  @override
  State<NotificationPreferencesCard> createState() =>
      _NotificationPreferencesCardState();
}

class _NotificationPreferencesCardState
    extends State<NotificationPreferencesCard> {
  List<WebPushNotificationPreference> _preferences = const [];
  bool _loading = true;
  bool _saving = false;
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final preferences = await widget.client.fetchNotificationPreferences();
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Bad state: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _update(String category, bool enabled) async {
    if (_saving) return;
    final previous = _preferences;
    setState(() {
      _saving = true;
      _error = null;
      _preferences = [
        for (final preference in previous)
          if (preference.category == category)
            WebPushNotificationPreference(
              category: preference.category,
              label: preference.label,
              description: preference.description,
              enabled: enabled,
              defaultEnabled: preference.defaultEnabled,
            )
          else
            preference,
      ];
    });

    try {
      final updated = await widget.client.updateNotificationPreferences({
        category: enabled,
      });
      if (!mounted) return;
      setState(() {
        _preferences = updated;
        _saving = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _preferences = previous;
        _error = error.toString().replaceFirst('Bad state: ', '');
        _saving = false;
      });
    }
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
            Text(
              'ตั้งค่าประเภทการแจ้งเตือน',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (!widget.client.isApiConfigured)
              const Text(
                'การตั้งค่านี้ต้องใช้ Organization Backend และบัญชีที่ลงชื่อเข้าใช้',
              )
            else if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_preferences.isEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error != null)
                    Text(
                      'โหลดการตั้งค่าไม่สำเร็จ: $_error',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('ลองอีกครั้ง'),
                  ),
                ],
              )
            else ...[
              for (final preference in _preferences)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(preference.label),
                  subtitle: Text(preference.description),
                  value: preference.enabled,
                  onChanged: _saving
                      ? null
                      : (enabled) => _update(preference.category, enabled),
                ),
              if (_error != null)
                Text(
                  'บันทึกการตั้งค่าไม่สำเร็จ: $_error',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              if (_saving)
                const LinearProgressIndicator(),
            ],
            const SizedBox(height: 8),
            Text(
              'การตั้งค่านี้มีผลเมื่อเปิด Push และลงทะเบียนอุปกรณ์แล้ว',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
