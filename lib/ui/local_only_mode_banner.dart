import 'package:flutter/material.dart';

/// Explains that data stays on this device when no shared API is configured.
class LocalOnlyModeBanner extends StatelessWidget {
  const LocalOnlyModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final message = isThai
        ? 'โหมดใช้งานในเครื่อง: ตารางเวรและการตั้งค่าจะบันทึกไว้ในอุปกรณ์นี้เท่านั้น ฟังก์ชันองค์กรและข้อมูลส่วนกลางยังไม่พร้อมใช้งาน'
        : 'Local-only mode: schedules and settings are stored on this device. Organization and shared-server features are unavailable.';

    return Material(
      color: colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.cloud_off_outlined, color: colors.onTertiaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: colors.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
