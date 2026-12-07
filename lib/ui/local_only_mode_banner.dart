import 'package:flutter/material.dart';

/// Explains that data stays on this device when no shared API is configured.
class LocalOnlyModeBanner extends StatelessWidget {
  const LocalOnlyModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final fullMessage = isThai
        ? 'โหมดใช้งานในเครื่อง: ตารางเวรและการตั้งค่าจะบันทึกไว้ในอุปกรณ์นี้เท่านั้น ฟังก์ชันองค์กรและข้อมูลส่วนกลางยังไม่พร้อมใช้งาน'
        : 'Local-only mode: schedules and settings are stored on this device. Organization and shared-server features are unavailable.';
    final shortMessage = isThai
        ? 'โหมดใช้งานในเครื่อง · ข้อมูลอยู่ในอุปกรณ์นี้เท่านั้น'
        : 'Local-only mode · Data stays on this device';

    return Tooltip(
      message: fullMessage,
      child: Semantics(
        label: fullMessage,
        child: Material(
          color: colors.tertiaryContainer,
          child: SizedBox(
            height: 22,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_off_outlined,
                    color: colors.onTertiaryContainer,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      shortMessage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onTertiaryContainer,
                        fontSize: 11,
                        height: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
