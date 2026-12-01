import 'package:flutter/material.dart';

/// Renders a deliberately conservative Markdown subset using Flutter text
/// widgets only. Raw HTML, embedded media, and link destinations are never
/// interpreted or fetched; they remain visible as source text.
class SafeMarkdownRenderer extends StatelessWidget {
  const SafeMarkdownRenderer({
    super.key,
    required this.markdown,
    this.selectable = true,
  });

  final String markdown;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final blocks = _parse(markdown);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < blocks.length; index++) ...[
          if (index > 0) const SizedBox(height: 8),
          _buildBlock(context, blocks[index], theme),
        ],
      ],
    );
  }

  Widget _buildBlock(
    BuildContext context,
    _MarkdownBlock block,
    ThemeData theme,
  ) {
    final text = block.text;
    final style = switch (block.kind) {
      _BlockKind.heading => theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      _BlockKind.quote => theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontStyle: FontStyle.italic,
      ),
      _BlockKind.code => theme.textTheme.bodySmall?.copyWith(
        fontFamily: 'monospace',
      ),
      _BlockKind.list => theme.textTheme.bodyMedium,
      _BlockKind.rule => theme.textTheme.bodySmall,
      _BlockKind.paragraph => theme.textTheme.bodyMedium,
    };
    if (block.kind == _BlockKind.rule) {
      return Divider(color: theme.colorScheme.outlineVariant);
    }
    final child = selectable
        ? SelectableText(text, style: style)
        : Text(text, style: style);
    if (block.kind == _BlockKind.code) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      );
    }
    if (block.kind == _BlockKind.quote) {
      return Container(
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: theme.colorScheme.outline,
              width: 3,
            ),
          ),
        ),
        child: child,
      );
    }
    return child;
  }

  static List<_MarkdownBlock> _parse(String source) {
    final result = <_MarkdownBlock>[];
    final paragraph = <String>[];
    final code = <String>[];
    var inCode = false;

    void flushParagraph() {
      if (paragraph.isNotEmpty) {
        result.add(_MarkdownBlock(
          _BlockKind.paragraph,
          paragraph.join('\n'),
        ));
        paragraph.clear();
      }
    }

    final lines = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    for (final line in lines) {
      if (line.trimLeft().startsWith('```')) {
        if (inCode) {
          result.add(_MarkdownBlock(_BlockKind.code, code.join('\n')));
          code.clear();
          inCode = false;
        } else {
          flushParagraph();
          inCode = true;
        }
        continue;
      }
      if (inCode) {
        code.add(line);
        continue;
      }
      if (line.trim().isEmpty) {
        flushParagraph();
        continue;
      }

      final heading = RegExp(r'^(#{1,6})\s+(.+?)\s*#*\s*$').firstMatch(line);
      if (heading != null) {
        flushParagraph();
        result.add(_MarkdownBlock(_BlockKind.heading, heading.group(2)!));
        continue;
      }
      if (RegExp(r'^\s*([-*_])\1{2,}\s*$').hasMatch(line)) {
        flushParagraph();
        result.add(const _MarkdownBlock(_BlockKind.rule, ''));
        continue;
      }
      final quote = RegExp(r'^\s*>\s?(.*)$').firstMatch(line);
      if (quote != null) {
        flushParagraph();
        result.add(_MarkdownBlock(_BlockKind.quote, quote.group(1)!));
        continue;
      }
      final bullet = RegExp(r'^\s*[-+*]\s+(.+)$').firstMatch(line);
      if (bullet != null) {
        flushParagraph();
        result.add(_MarkdownBlock(_BlockKind.list, '•  ${bullet.group(1)!}'));
        continue;
      }
      final ordered = RegExp(r'^\s*\d+[.)]\s+(.+)$').firstMatch(line);
      if (ordered != null) {
        flushParagraph();
        result.add(_MarkdownBlock(_BlockKind.list, line.trim()));
        continue;
      }
      paragraph.add(line);
    }
    if (inCode) {
      result.add(_MarkdownBlock(_BlockKind.code, code.join('\n')));
    }
    flushParagraph();
    return result;
  }
}

enum _BlockKind { heading, paragraph, list, quote, code, rule }

class _MarkdownBlock {
  const _MarkdownBlock(this.kind, this.text);

  final _BlockKind kind;
  final String text;
}
