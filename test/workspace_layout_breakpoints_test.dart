import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/ui/workspace_layout_breakpoints.dart';

void main() {
  group('WorkspaceLayoutBreakpoints', () {
    test('uses compact app bar below the supported width threshold', () {
      expect(WorkspaceLayoutBreakpoints.useCompactAppBar(320), isTrue);
      expect(WorkspaceLayoutBreakpoints.useCompactAppBar(679.9), isTrue);
    });

    test('keeps expanded app bar at and above the width threshold', () {
      expect(WorkspaceLayoutBreakpoints.useCompactAppBar(680), isFalse);
      expect(WorkspaceLayoutBreakpoints.useCompactAppBar(1024), isFalse);
    });

    test('forces horizontal navigation below the compact navigation threshold', () {
      expect(WorkspaceLayoutBreakpoints.useHorizontalNavigation(320), isTrue);
      expect(WorkspaceLayoutBreakpoints.useHorizontalNavigation(759.9), isTrue);
      expect(WorkspaceLayoutBreakpoints.useHorizontalNavigation(760), isFalse);
      expect(WorkspaceLayoutBreakpoints.useHorizontalNavigation(1024), isFalse);
    });

    test('uses compact content spacing below the compact width threshold', () {
      expect(WorkspaceLayoutBreakpoints.useCompactContent(390), isTrue);
      expect(WorkspaceLayoutBreakpoints.contentPadding(390), 8);
    });

    test('uses standard content spacing at and above the compact width threshold', () {
      expect(WorkspaceLayoutBreakpoints.useCompactContent(600), isFalse);
      expect(WorkspaceLayoutBreakpoints.contentPadding(600), 20);
      expect(WorkspaceLayoutBreakpoints.contentPadding(1280), 20);
    });
  });
}
