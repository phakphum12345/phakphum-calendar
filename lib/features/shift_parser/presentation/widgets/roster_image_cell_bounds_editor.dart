import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../domain/roster_source_location.dart';

/// Lets a reviewer draw the actual source-cell rectangle over the exact
/// cropped bitmap used by OCR. The result is normalized to that bitmap.
class RosterImageCellBoundsEditor extends StatefulWidget {
  const RosterImageCellBoundsEditor({
    required this.imageBytes,
    required this.imageWidth,
    required this.imageHeight,
    required this.onChanged,
    this.value,
    super.key,
  }) : assert(imageWidth > 0),
       assert(imageHeight > 0);

  final Uint8List imageBytes;
  final int imageWidth;
  final int imageHeight;
  final RosterSourceBounds? value;
  final ValueChanged<RosterSourceBounds> onChanged;

  @override
  State<RosterImageCellBoundsEditor> createState() =>
      _RosterImageCellBoundsEditorState();
}

class _RosterImageCellBoundsEditorState
    extends State<RosterImageCellBoundsEditor> {
  Offset? _dragStart;
  Offset? _dragCurrent;

  Rect? get _valueRect {
    final value = widget.value;
    if (value == null) return null;
    return Rect.fromLTRB(
      value.left,
      value.top,
      value.right,
      value.bottom,
    );
  }

  Rect? get _draftRect {
    final start = _dragStart;
    final current = _dragCurrent;
    if (start == null || current == null) return null;
    return Rect.fromPoints(start, current);
  }

  Offset _normalized(Offset local, Size size) => Offset(
    (local.dx / size.width).clamp(0.0, 1.0),
    (local.dy / size.height).clamp(0.0, 1.0),
  );

  void _start(DragStartDetails details, Size size) {
    final point = _normalized(details.localPosition, size);
    setState(() {
      _dragStart = point;
      _dragCurrent = point;
    });
  }

  void _update(DragUpdateDetails details, Size size) {
    setState(() => _dragCurrent = _normalized(details.localPosition, size));
  }

  void _finish() {
    final rect = _draftRect;
    setState(() {
      _dragStart = null;
      _dragCurrent = null;
    });
    if (rect == null || rect.width < 0.002 || rect.height < 0.002) return;
    widget.onChanged(
      RosterSourceBounds(
        left: rect.left,
        top: rect.top,
        right: rect.right,
        bottom: rect.bottom,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ลากกรอบครอบเซลล์เวรจริงจากภาพต้นฉบับ',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        AspectRatio(
          aspectRatio: widget.imageWidth / widget.imageHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              return GestureDetector(
                key: const ValueKey('roster-image-cell-bounds-canvas'),
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) => _start(details, size),
                onPanUpdate: (details) => _update(details, size),
                onPanEnd: (_) => _finish(),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(widget.imageBytes, fit: BoxFit.fill),
                    CustomPaint(
                      painter: _CellBoundsPainter(
                        confirmed: _valueRect,
                        draft: _draftRect,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.value == null
              ? 'ยังไม่กำหนดกรอบเซลล์ • ลากบนภาพเพื่อกำหนด'
              : 'กรอบที่ยืนยัน: '
                  '${widget.value!.left.toStringAsFixed(3)},'
                  '${widget.value!.top.toStringAsFixed(3)} → '
                  '${widget.value!.right.toStringAsFixed(3)},'
                  '${widget.value!.bottom.toStringAsFixed(3)}',
        ),
        if (widget.value != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => widget.onChanged(
                RosterSourceBounds(
                  left: 0.001,
                  top: 0.001,
                  right: 0.002,
                  bottom: 0.002,
                ),
              ),
              icon: const Icon(Icons.refresh),
              label: const Text('ล้างกรอบและวาดใหม่'),
            ),
          ),
      ],
    );
  }
}

class _CellBoundsPainter extends CustomPainter {
  const _CellBoundsPainter({this.confirmed, this.draft});

  final Rect? confirmed;
  final Rect? draft;

  @override
  void paint(Canvas canvas, Size size) {
    void draw(Rect? rect, Color color, {bool fill = false}) {
      if (rect == null) return;
      final target = Rect.fromLTRB(
        rect.left * size.width,
        rect.top * size.height,
        rect.right * size.width,
        rect.bottom * size.height,
      );
      canvas.drawRect(
        target,
        Paint()
          ..color = color.withValues(alpha: fill ? 0.18 : 1)
          ..style = fill ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    draw(confirmed, Colors.green);
    draw(draft, Colors.amber, fill: true);
    draw(draft, Colors.amber);
  }

  @override
  bool shouldRepaint(covariant _CellBoundsPainter oldDelegate) =>
      oldDelegate.confirmed != confirmed || oldDelegate.draft != draft;
}
