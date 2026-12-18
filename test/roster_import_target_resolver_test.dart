import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/application/roster_import_target_resolver.dart';

void main() {
  const resolver = RosterImportTargetResolver();

  test('uses the sole observed worker when importing a one-person roster', () {
    final result = resolver.resolve(
      configuredTargetNames: const [],
      observedWorkerNames: const ['  นาย สมชาย   ใจดี ', 'นาย สมชาย ใจดี'],
    );

    expect(result.targetNames, ['นาย สมชาย ใจดี']);
    expect(result.availableNames, ['นาย สมชาย ใจดี']);
    expect(result.requiresSelection, isFalse);
    expect(result.hasNoIdentityEvidence, isFalse);
  });

  test('does not guess when a local source contains multiple workers', () {
    final result = resolver.resolve(
      configuredTargetNames: const [],
      observedWorkerNames: const ['นาย ก', 'นาย ข', 'นาย ก'],
    );

    expect(result.targetNames, isEmpty);
    expect(result.availableNames, ['นาย ก', 'นาย ข']);
    expect(result.requiresSelection, isTrue);
  });

  test('an explicit local target wins over multiple source workers', () {
    final result = resolver.resolve(
      configuredTargetNames: const ['ผู้ใช้ที่เลือก'],
      observedWorkerNames: const ['นาย ก', 'ผู้ใช้ที่เลือก', 'นาย ข'],
    );

    expect(result.targetNames, ['ผู้ใช้ที่เลือก']);
    expect(result.availableNames, ['นาย ก', 'ผู้ใช้ที่เลือก', 'นาย ข']);
    expect(result.requiresSelection, isFalse);
  });

  test('does not guess when a configured short name matches multiple people', () {
    final result = resolver.resolve(
      configuredTargetNames: const ['Somchai'],
      observedWorkerNames: const ['Somchai A', 'Somchai B'],
    );

    expect(result.targetNames, isEmpty);
    expect(result.availableNames, ['Somchai A', 'Somchai B']);
    expect(result.requiresSelection, isTrue);
    expect(result.configuredTargetNotFound, isFalse);
  });

  test('reports a configured name that is absent from the source', () {
    final result = resolver.resolve(
      configuredTargetNames: const ['Person Not In File'],
      observedWorkerNames: const ['Somchai A', 'Somchai B'],
    );

    expect(result.targetNames, isEmpty);
    expect(result.requiresSelection, isTrue);
    expect(result.configuredTargetNotFound, isTrue);
  });

  test('reports missing identity evidence without requiring sign-in', () {
    final result = resolver.resolve(
      configuredTargetNames: const [],
      observedWorkerNames: const [' ', ''],
    );

    expect(result.targetNames, isEmpty);
    expect(result.availableNames, isEmpty);
    expect(result.hasNoIdentityEvidence, isTrue);
  });
}
