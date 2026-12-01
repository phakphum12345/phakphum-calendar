import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phakphum_calendar/features/documentation/presentation/safe_markdown_renderer.dart';

void main() {
  testWidgets('renders common Markdown blocks as Flutter text widgets', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SafeMarkdownRenderer(
          markdown: '# Heading\n\nA paragraph\n\n- first item\n- second item\n\n> quoted',
        ),
      ),
    ));

    expect(find.text('Heading'), findsOneWidget);
    expect(find.text('A paragraph'), findsOneWidget);
    expect(find.text('•  first item'), findsOneWidget);
    expect(find.text('•  second item'), findsOneWidget);
    expect(find.text('quoted'), findsOneWidget);
  });

  testWidgets('keeps raw HTML and script payloads inert and visible', (tester) async {
    const payload = '<script>alert(1)</script>\n<img src=x onerror=alert(2)>';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SafeMarkdownRenderer(markdown: payload)),
    ));

    expect(find.text(payload), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('does not activate javascript or remote image syntax', (tester) async {
    const payload = '[run](javascript:alert(1))\n\n![tracking](https://example.invalid/pixel)';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SafeMarkdownRenderer(markdown: payload)),
    ));

    expect(
      find.byWidgetPredicate(
        (widget) => widget is SelectableText &&
            widget.data == '[run](javascript:alert(1))',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is SelectableText &&
            widget.data == '![tracking](https://example.invalid/pixel)',
      ),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byType(SelectableText), findsNWidgets(2));
  });

  testWidgets('renders fenced code as selectable text without execution', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SafeMarkdownRenderer(markdown: '```dart\nprint(1);\n```')),
    ));

    expect(find.text('print(1);'), findsOneWidget);
  });
}
