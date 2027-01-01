# Backend Blockers - 2026-12-27 20:19

Total: 15 จุด

## lib\features\api\application\api_request_context.dart
- L3: `/// Creates and resolves request correlation identifiers for backend API calls.`

## lib\features\shift_parser\application\roster_template_catalog_service.dart
- L373: `throw StateError('This roster catalog scope is not supported by the current backend API.');`

## lib\features\shift_pay\presentation\widgets\shift_pay_calculation_history_card.dart
- L43: `subtitle: Text('เชื่อมต่อ Backend เพื่อดูประวัติ Snapshot'),`

## lib\features\shift_pay\presentation\widgets\shift_pay_employee_statement_card.dart
- L190: `subtitle: Text('เชื่อมต่อ Backend เพื่ออ่านใบสรุปที่ออกแล้ว'),`

## lib\features\shift_pay\presentation\widgets\shift_pay_employment_profile_card.dart
- L309: `'ต้องเชื่อมต่อ Backend ก่อนจึงจะจัดเก็บข้อมูลค่าตอบแทนได้',`

## lib\features\shift_pay\presentation\widgets\shift_pay_monthly_statement_card.dart
- L365: `subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะออกใบสรุปได้'),`

## lib\features\shift_pay\presentation\widgets\shift_pay_personal_estimate_card.dart
- L517: `subtitle: Text('ตั้งค่า Backend API ก่อนใช้การบันทึกประมาณการส่วนตัว'),`

## lib\features\shift_pay\presentation\widgets\shift_pay_rules_card.dart
- L637: `subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะตั้งค่ากฎได้'),`

## lib\features\shift_pay\presentation\widgets\shift_work_confirmation_card.dart
- L360: `subtitle: Text('ต้องเชื่อมต่อ Backend ก่อนจึงจะยืนยันและอนุมัติเวรได้'),`

## lib\ui\local_only_mode_banner.dart
- L27: `(true, true) => 'ตารางในเครื่อง · เงินเวรตั้งค่า Backend แล้ว',`

## test\features\shift_pay_calculation_history_card_test.dart
- L150: `expect(find.text('เชื่อมต่อ Backend เพื่อดูประวัติ Snapshot'), findsOneWidget);`

## test\features\shift_pay_employment_profile_card_test.dart
- L32: `find.text('ต้องเชื่อมต่อ Backend ก่อนจึงจะจัดเก็บข้อมูลค่าตอบแทนได้'),`

## test\features\shift_pay_monthly_statement_card_test.dart
- L32: `expect(find.text('ต้องเชื่อมต่อ Backend ก่อนจึงจะออกใบสรุปได้'), findsOneWidget);`

## test\features\shift_work_confirmation_card_test.dart
- L50: `expect(find.text('ต้องเชื่อมต่อ Backend ก่อนจึงจะยืนยันและอนุมัติเวรได้'), findsOneWidget);`

## test\local_only_mode_banner_test.dart
- L48: `find.textContaining('ตารางในเครื่อง · เงินเวรตั้งค่า Backend แล้ว'),`

