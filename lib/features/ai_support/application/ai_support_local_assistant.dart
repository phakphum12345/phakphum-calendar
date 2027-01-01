/// Versioned offline help content for the AI Support prototype.
///
/// This service is deterministic and does not call a model or network.
class AiSupportLocalAnswer {
  const AiSupportLocalAnswer({
    required this.text,
    required this.sourceTitle,
    required this.sourcePath,
    required this.knowledgeBaseVersion,
  });

  final String text;
  final String sourceTitle;
  final String sourcePath;
  final String knowledgeBaseVersion;
}

class AiSupportLocalAssistant {
  const AiSupportLocalAssistant();

  static const knowledgeBaseVersion = '2026-11-29.1';

  AiSupportLocalAnswer answer(String question) {
    final value = question.toLowerCase();

    if (_containsAny(value, const [
      'ยกเวร',
      'รับเวร',
      'แลกเวร',
      'exchange',
      'give up',
    ])) {
      return _answer(
        'การทำรายการเวรมี 3 แบบหลัก:\n'
            '• ยกเวร: ผู้ขอยกเวรส่งเวรให้ผู้รับ ผู้รับต้องยืนยันหรือปฏิเสธ และบางหน่วยงานอาจต้องให้ผู้ดูแลอนุมัติ\n'
            '• แลกเวร: บุคลากรสองคนยินยอมโอนเวรให้กันทั้งสองด้านในรายการเดียว\n'
            '• แลกแล้วคืน: มีเวรหลักและภาระเวรคืนแยกเป็นคนละขา\n\n'
            'ตรวจ timeline และผู้เข้าร่วมก่อนดำเนินการ การเขียนกิจกรรมลง Google Calendar ไม่ได้แปลว่าปฏิบัติงานสำเร็จ ต้องมีการยืนยัน fulfillment ตามขั้นตอนด้วย',
        'คู่มือรายการยกเวร รับเวร และแลกเวร',
        'docs/ROSTER_SHIFT_TRANSACTIONS_AND_TIMELINE.md',
      );
    }

    if (_containsAny(value, const [
      'เงินเวร',
      'ค่าตอบแทน',
      'รายชั่วโมง',
      'รายวัน',
      'shift pay',
      'payroll',
    ])) {
      return _answer(
        'แยกการตั้งค่าออกเป็น 3 เรื่อง:\n'
            '• ความสัมพันธ์การจ้าง เช่น พนักงานหรือลูกจ้างอิสระ\n'
            '• ฐานคำนวณ เช่น เงินเดือน รายชั่วโมง รายวัน หรือรายเวร\n'
            '• รอบจ่าย เช่น รายสัปดาห์หรือรายเดือน\n\n'
            'โหมด Personal / Organization / Hybrid เป็นแหล่งที่มาของกฎ ไม่ใช่ประเภทการจ้างหรือฐานค่าตอบแทน รายชั่วโมงต้องใช้ชั่วโมงจริงที่ผู้ปฏิบัติงานระบุและผู้ดูแลอนุมัติ ส่วนรายวันใช้หน่วยวันจริงที่อนุมัติแล้ว ตารางเวรที่วางแผนไว้เพียงอย่างเดียวไม่ใช่หลักฐานการจ่ายเงิน',
        'แบบจำลองความสัมพันธ์การจ้างและค่าตอบแทน',
        'docs/workforce/EMPLOYMENT_AND_COMPENSATION_MODEL.md',
      );
    }

    if (_containsAny(value, const [
      'excel',
      'csv',
      'นำเข้า',
      'import',
      'ไฟล์',
    ])) {
      return _answer(
        'สำหรับ AI Support รุ่นนี้ สามารถวางข้อมูลตารางแบบ CSV/TSV ในช่องสนทนาเพื่อคัดกรองเบื้องต้นในเครื่องได้เท่านั้น ยังไม่ได้อ่านไฟล์ Excel โดยตรงหรือดึงตารางที่เปิดอยู่มาให้อัตโนมัติ\n\n'
            'หากต้องการนำเข้าไฟล์ ให้ใช้เมนูนำเข้าของแอป ตรวจการจับคู่คอลัมน์ วันที่ ชื่อบุคลากร และรหัสเวร แล้วตรวจตัวอย่างกับต้นฉบับก่อนบันทึก อย่าให้คำแนะนำจาก AI แทนการยืนยันข้อมูลจริง',
        'ขอบเขต AI Support และการวิเคราะห์ตารางที่วาง',
        'docs/AI_SUPPORT_CHAT.md',
      );
    }

    if (_containsAny(value, const [
      'ซิงก์',
      'sync',
      'google calendar',
      'ปฏิทิน',
    ])) {
      return _answer(
        'ก่อนซิงก์ ให้ตรวจรายการใน Preview ว่ามี Add, Update, Delete, Unchanged หรือ Blocked อย่างไร\n'
            '• ถ้ามีรายการ Blocked, ไม่มีการเปลี่ยนแปลง หรือกำลังซิงก์อยู่ ปุ่มยืนยันจะไม่พร้อมใช้งาน\n'
            '• ตรวจวันที่ เวลา เขตเวลา และรายการซ้ำให้ครบ\n'
            '• ยืนยัน Preview ด้วยตนเองทุกครั้ง\n\n'
            'AI Support ไม่ได้เริ่มซิงก์หรือเปลี่ยนข้อมูลให้',
        'คู่มือ Preview และการซิงก์ปฏิทิน',
        'docs/CALENDAR_PREVIEW_AND_SYNC.md',
      );
    }

    return _answer(
      'ตอนนี้ผมทำงานในโหมดช่วยเหลือออฟไลน์จากคู่มือในแอป ยังไม่ได้เชื่อมต่อโมเดล AI จริงหรือค้นเว็บสด\n\n'
          'ลองถามเรื่องการยกเวร/แลกเวร การตั้งค่าเงินเวร การนำเข้า CSV/Excel หรือการตรวจ Preview ก่อนซิงก์ได้ หากเป็นข้อมูลเฉพาะตาราง โปรดวางเฉพาะข้อมูลที่ต้องการตรวจ และตรวจผลกับต้นฉบับก่อนนำไปใช้',
      'คู่มือขอบเขต AI Support',
      'docs/AI_SUPPORT_CHAT.md',
    );
  }

  AiSupportLocalAnswer _answer(
    String text,
    String sourceTitle,
    String sourcePath,
  ) => AiSupportLocalAnswer(
    text: text,
    sourceTitle: sourceTitle,
    sourcePath: sourcePath,
    knowledgeBaseVersion: knowledgeBaseVersion,
  );

  bool _containsAny(String value, List<String> terms) =>
      terms.any(value.contains);
}
