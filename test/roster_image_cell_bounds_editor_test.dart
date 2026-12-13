import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/shift_parser/domain/roster_source_location.dart';
import 'package:phakphum_calendar/features/shift_parser/presentation/widgets/roster_image_cell_bounds_editor.dart';

void main() {
  const imageBytes = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC';

  testWidgets('records a reviewer-drawn normalized source cell rectangle', (tester) async {
    RosterSourceBounds? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: RosterImageCellBoundsEditor(
              imageBytes: Uint8List.fromList(base64Decode(imageBytes)),
              imageWidth: 200,
              imageHeight: 100,
              onChanged: (value) => selected = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final canvas = find.byKey(const ValueKey('roster-image-cell-bounds-canvas'));
    final box = tester.renderObject<RenderBox>(canvas);
    final gesture = await tester.startGesture(box.localToGlobal(const Offset(30, 15)));
    await gesture.moveTo(box.localToGlobal(const Offset(240, 105)));
    await gesture.up();
    await tester.pump();

    expect(selected, isNotNull);
    expect(selected!.left, closeTo(0.1, 0.01));
    expect(selected!.top, closeTo(0.1, 0.01));
    expect(selected!.right, closeTo(0.8, 0.01));
    expect(selected!.bottom, closeTo(0.7, 0.01));
  });

  testWidgets('clears a previously confirmed cell rectangle', (tester) async {
    RosterSourceBounds? selected = RosterSourceBounds(
      left: 0.1,
      top: 0.1,
      right: 0.8,
      bottom: 0.7,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: RosterImageCellBoundsEditor(
              imageBytes: Uint8List.fromList(base64Decode(imageBytes)),
              imageWidth: 200,
              imageHeight: 100,
              value: selected,
              onChanged: (value) => selected = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('ล้างกรอบและวาดใหม่'));
    await tester.pump();

    expect(selected, isNull);
  });
}
