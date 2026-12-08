import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class FormattedMessageText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Color linkColor;
  final Color codeBgColor;

  const FormattedMessageText({
    super.key,
    required this.text,
    required this.style,
    required this.linkColor,
    required this.codeBgColor,
  });

  @override
  State<FormattedMessageText> createState() => _FormattedMessageTextState();
}

class _FormattedMessageTextState extends State<FormattedMessageText> {
  static final _tokenRe = RegExp(
    r'(https?:\/\/[^\s<]+)|`([^`\n]+)`|\*([^*\n]+)\*|_([^_\n]+)_|~([^~\n]+)~',
  );

  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FormattedMessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      for (final r in _recognizers) {
        r.dispose();
      }
      _recognizers.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final matches = _tokenRe.allMatches(widget.text).toList();
    if (matches.isEmpty) {
      return Text(widget.text, style: widget.style);
    }

    final spans = <InlineSpan>[];
    var lastIdx = 0;

    for (final m in matches) {
      if (m.start > lastIdx) {
        spans.add(TextSpan(text: widget.text.substring(lastIdx, m.start)));
      }

      final url = m.group(1);
      final code = m.group(2);
      final bold = m.group(3);
      final italic = m.group(4);
      final strike = m.group(5);

      if (url != null) {
        final cleanUrl = url.replaceFirst(RegExp(r'[),.!?:;]+$'), '');
        final trailing = url.substring(cleanUrl.length);
        final rec = TapGestureRecognizer()
          ..onTap = () {
            final uri = Uri.tryParse(cleanUrl);
            if (uri != null) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          };
        _recognizers.add(rec);
        spans.add(
          TextSpan(
            text: cleanUrl,
            recognizer: rec,
            style: widget.style.copyWith(
              color: widget.linkColor,
              decoration: TextDecoration.underline,
            ),
          ),
        );
        if (trailing.isNotEmpty) {
          spans.add(TextSpan(text: trailing));
        }
      } else if (code != null) {
        spans.add(
          TextSpan(
            text: code,
            style: widget.style.copyWith(
              fontFamily: 'monospace',
              backgroundColor: widget.codeBgColor,
            ),
          ),
        );
      } else if (bold != null) {
        spans.add(
          TextSpan(
            text: bold,
            style: widget.style.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (italic != null) {
        spans.add(
          TextSpan(
            text: italic,
            style: widget.style.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (strike != null) {
        spans.add(
          TextSpan(
            text: strike,
            style: widget.style.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
      }
      lastIdx = m.end;
    }

    if (lastIdx < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(lastIdx)));
    }

    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}
