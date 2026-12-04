import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/shift_code_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShiftCodeRegistry', () {
    late ShiftCodeRegistry registry;

    setUpAll(() async {
      registry = await const ShiftCodeRegistryLoader().load();
    });

    test('loads the bundled source-backed registry with valid references', () {
      expect(registry.schemaVersion, 1);
      expect(registry.sources, hasLength(15));
      expect(registry.entries, hasLength(40));
      for (final entry in registry.entries) {
        expect(entry.sourceIds, isNotEmpty);
        for (final sourceId in entry.sourceIds) {
          expect(registry.sources, contains(sourceId));
        }
      }
    });

    test('keeps ambiguous L unresolved without a source profile', () {
      final result = registry.lookup('L');

      expect(result.status, ShiftCodeLookupStatus.ambiguous);
      expect(result.candidates, hasLength(2));
      expect(result.needsReview, isTrue);
    });

    test('uses source evidence to narrow L without auto-confirming it', () {
      final late = registry.lookup('L', sourceId: 'squadra-monthly');
      final leave = registry.lookup('L', sourceId: 'emplotec-duty');

      expect(late.status, ShiftCodeLookupStatus.confirmationRequired);
      expect(late.candidates.single.displayName, 'Late shift');
      expect(leave.status, ShiftCodeLookupStatus.confirmationRequired);
      expect(leave.candidates.single.displayName, contains('Leave'));
    });

    test('does not normalize code case or transliterate Thai codes', () {
      expect(registry.lookup('e').candidates.single.code, 'e');
      expect(registry.lookup('E').candidates, isNotEmpty);
      expect(registry.lookup('ช').candidates.single.displayName, 'เวรเช้า');
      expect(registry.lookup('ch').status, ShiftCodeLookupStatus.unknown);
    });

    test('unknown source profiles cannot broaden into global matches', () {
      final result = registry.lookup('E', sourceId: 'not-a-real-source');

      expect(result.sourceKnown, isFalse);
      expect(result.status, ShiftCodeLookupStatus.unknown);
      expect(result.candidates, isEmpty);
    });

    test('does not expose template time examples as confirmed shift times', () {
      final result = registry.lookup('D7', sourceId: 'clockestra-healthcare');

      expect(
        result.candidates.single.timeExample,
        '07:00-15:00 (template example)',
      );
      expect(result.status, ShiftCodeLookupStatus.confirmationRequired);
    });

    test('rejects entries with references to missing sources', () {
      const invalid = '''
      {
        "sources": [],
        "entries": [{
          "id": "bad",
          "code": "X",
          "category": "work_shift",
          "displayName": "Unknown",
          "locale": "en",
          "meaning": "Unknown",
          "sourceIds": ["missing"],
          "contextual": true,
          "requiresLocalConfirmation": true
        }]
      }
      ''';

      expect(
        () => ShiftCodeRegistry.fromJsonString(invalid),
        throwsFormatException,
      );
    });
  });
}
