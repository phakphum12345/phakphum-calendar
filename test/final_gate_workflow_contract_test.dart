import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Final Gate recognizes every platform backend artifact guard', () {
    final finalGate = File('.github/workflows/final-gate.yml').readAsStringSync();
    for (final platform in ['windows', 'android', 'ios', 'linux']) {
      final workflow = File('.github/workflows/$platform.yml').readAsStringSync();
      expect(
        workflow,
        contains('name: Require a backend origin for production artifact'),
        reason: '$platform workflow must expose the guard step expected by Final Gate.',
      );
    }
    final macos = File('.github/workflows/macos.yml').readAsStringSync();
    expect(
      macos,
      contains('name: Require backend origin and native OAuth for production artifact'),
    );
    expect(
      finalGate,
      contains(
        'select(.name == "Require a backend origin for production artifact" or .name == "Require backend origin and native OAuth for production artifact")',
      ),
    );
  });
}
