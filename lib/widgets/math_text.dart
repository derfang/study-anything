import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// Renders mixed prose with inline `$...$` and display `$$...$$` LaTeX math
/// natively offline using `flutter_math_fork`, with safe raw-text fallback.
class MathText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign textAlign;
  final Color? mathColor;

  const MathText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.mathColor,
  });

  static final RegExp _blockRegex = RegExp(r'\$\$([\s\S]+?)\$\$');
  static final RegExp _inlineRegex = RegExp(r'(?<!\\)\$([^\$\n]+?)(?<!\\)\$');

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ??
        Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white,
              fontSize: 15,
              height: 1.45,
            ) ??
        const TextStyle(color: Colors.white, fontSize: 15, height: 1.45);
    final effectiveMathColor = mathColor ?? baseStyle.color ?? Colors.white;

    final segments = _splitDisplayBlocks(text);
    if (segments.length == 1 && !segments.first.isDisplayMath) {
      return _buildInlineParagraph(segments.first.content, baseStyle, effectiveMathColor);
    }

    return Column(
      crossAxisAlignment: textAlign == TextAlign.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final seg in segments)
          if (seg.isDisplayMath)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _buildTexWidget(
                  seg.content,
                  baseStyle.copyWith(
                    fontSize: (baseStyle.fontSize ?? 15) + 2,
                    color: effectiveMathColor,
                  ),
                  mathStyle: MathStyle.display,
                ),
              ),
            )
          else if (seg.content.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: _buildInlineParagraph(
                seg.content.trim(),
                baseStyle,
                effectiveMathColor,
              ),
            ),
      ],
    );
  }

  Widget _buildInlineParagraph(
    String input,
    TextStyle baseStyle,
    Color mathColor,
  ) {
    final matches = _inlineRegex.allMatches(input).toList();
    if (matches.isEmpty) {
      return Text(
        input.replaceAll(r'\$', r'$'),
        style: baseStyle,
        textAlign: textAlign,
      );
    }

    final spans = <InlineSpan>[];
    int cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(
          TextSpan(
            text: input.substring(cursor, m.start).replaceAll(r'\$', r'$'),
            style: baseStyle,
          ),
        );
      }
      final tex = m.group(1)?.trim() ?? '';
      if (tex.isNotEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: _buildTexWidget(
                tex,
                baseStyle.copyWith(color: mathColor),
                mathStyle: MathStyle.text,
              ),
            ),
          ),
        );
      }
      cursor = m.end;
    }

    if (cursor < input.length) {
      spans.add(
        TextSpan(
          text: input.substring(cursor).replaceAll(r'\$', r'$'),
          style: baseStyle,
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans, style: baseStyle),
      textAlign: textAlign,
    );
  }

  Widget _buildTexWidget(
    String tex,
    TextStyle textStyle, {
    required MathStyle mathStyle,
  }) {
    return Math.tex(
      tex,
      mathStyle: mathStyle,
      textStyle: textStyle,
      onErrorFallback: (err) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.amber.withAlpha(25),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          tex,
          style: textStyle.copyWith(
            fontFamily: 'monospace',
            color: Colors.amberAccent,
          ),
        ),
      ),
    );
  }

  List<_MathSegment> _splitDisplayBlocks(String input) {
    final matches = _blockRegex.allMatches(input).toList();
    if (matches.isEmpty) {
      return [_MathSegment(input, isDisplayMath: false)];
    }

    final list = <_MathSegment>[];
    int cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        list.add(
          _MathSegment(input.substring(cursor, m.start), isDisplayMath: false),
        );
      }
      final tex = m.group(1)?.trim() ?? '';
      if (tex.isNotEmpty) {
        list.add(_MathSegment(tex, isDisplayMath: true));
      }
      cursor = m.end;
    }
    if (cursor < input.length) {
      list.add(_MathSegment(input.substring(cursor), isDisplayMath: false));
    }
    return list;
  }
}

class _MathSegment {
  final String content;
  final bool isDisplayMath;
  const _MathSegment(this.content, {required this.isDisplayMath});
}
