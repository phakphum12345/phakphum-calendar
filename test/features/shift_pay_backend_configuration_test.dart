import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_pay/infrastructure/shift_pay_backend_configuration.dart';

void main() {
  group('ShiftPayBackendConfiguration.resolveBaseUrl', () {
    test('prefers the dedicated Shift Pay API origin', () {
      expect(
        ShiftPayBackendConfiguration.resolveBaseUrl(
          shiftPayApiBaseUrl: 'https://pay.example.test/',
          organizationApiBaseUrl: 'https://organization.example.test/',
        ),
        'https://pay.example.test/',
      );
    });

    test('falls back to the organization API for existing deployments', () {
      expect(
        ShiftPayBackendConfiguration.resolveBaseUrl(
          shiftPayApiBaseUrl: '  ',
          organizationApiBaseUrl: 'https://organization.example.test/',
        ),
        'https://organization.example.test/',
      );
    });

    test('keeps Shift Pay disconnected when neither origin is configured', () {
      expect(
        ShiftPayBackendConfiguration.resolveBaseUrl(
          shiftPayApiBaseUrl: '',
          organizationApiBaseUrl: '',
        ),
        isEmpty,
      );
    });

    test('trims configuration whitespace without changing the origin', () {
      expect(
        ShiftPayBackendConfiguration.resolveBaseUrl(
          shiftPayApiBaseUrl: '  https://pay.example.test  ',
          organizationApiBaseUrl: '',
        ),
        'https://pay.example.test',
      );
    });
  });
}
