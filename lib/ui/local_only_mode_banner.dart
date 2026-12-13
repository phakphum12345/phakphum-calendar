import 'package:flutter/material.dart';

/// Explains which data remains local when no shared Schedule API is configured.
class LocalOnlyModeBanner extends StatelessWidget {
  const LocalOnlyModeBanner({
    super.key,
    this.shiftPayBackendConfigured = false,
  });

  final bool shiftPayBackendConfigured;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final fullMessage = switch ((isThai, shiftPayBackendConfigured)) {
      (true, true) =>
        'โหมดตารางในเครื่อง: ตารางเวรและการตั้งค่าตารางยังอยู่ในอุปกรณ์นี้ แต่ข้อมูลค่าตอบแทนและการยืนยันการปฏิบัติงานบันทึกผ่าน Backend ส่วนกลาง',
      (true, false) =>
        'โหมดใช้งานในเครื่อง: ตารางเวรและการตั้งค่าจะบันทึกไว้ในอุปกรณ์นี้เท่านั้น ฟังก์ชันองค์กรและข้อมูลส่วนกลางยังไม่พร้อมใช้งาน',
      (false, true) =>
        'Local Schedule mode: schedules and schedule settings stay on this device. Compensation and work-confirmation records use the shared backend.',
      (false, false) =>
        'Local-only mode: schedules and settings are stored on this device. Organization and shared-server features are unavailable.',
    };
    final shortMessage = switch ((isThai, shiftPayBackendConfigured)) {
      (true, true) => 'ตารางในเครื่อง · เงินเวรตั้งค่า Backend แล้ว',
      (true, false) => 'โหมดใช้งานในเครื่อง · ข้อมูลอยู่ในอุปกรณ์นี้เท่านั้น',
      (false, true) => 'Local schedules · Shift Pay backend configured',
      (false, false) => 'Local-only mode · Data stays on this device',
    };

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
                    shiftPayBackendConfigured
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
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
