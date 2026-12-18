import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Renders note text with clickable URLs and `==highlighted==` runs.
class LinkifiedText extends StatefulWidget {
  final String text;
  final ValueChanged<String> onOpenUrl;
  final TextStyle? style;

  const LinkifiedText({
    Key? key,
    required this.text,
    required this.onOpenUrl,
    this.style,
  }) : super(key: key);

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(covariant LinkifiedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _disposeRecognizers();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final baseStyle = widget.style ??
        GoogleFonts.inter(
          fontSize: 13.5,
          color: const Color(0xFF475569),
          height: 1.5,
        );
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: noteSpans(widget.text, baseStyle, widget.onOpenUrl, _recognizers),
      ),
    );
  }
}

/// Splits [text] into plain, link and highlight spans. Public for tests.
List<InlineSpan> noteSpans(
  String text,
  TextStyle baseStyle,
  ValueChanged<String> onOpenUrl,
  List<TapGestureRecognizer> recognizers,
) {
  // shortcut: highlights need == markers and links need http; a full markdown parser is not worth it yet.
  final tokenRegex = RegExp(r'==([^=]+)==|https?://[^\s<>"]+');
  final linkStyle = baseStyle.copyWith(
    fontWeight: FontWeight.w500,
    color: const Color(0xFF9E0B0F),
    decoration: TextDecoration.underline,
    decorationColor: const Color(0xFF9E0B0F),
  );
  final spans = <InlineSpan>[];
  int cursor = 0;
  for (final match in tokenRegex.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
    }
    final highlight = match.group(1);
    if (highlight != null) {
      spans.add(TextSpan(
        text: highlight,
        style: baseStyle.copyWith(backgroundColor: const Color(0xFFFFE58F)),
      ));
    } else {
      var url = match.group(0)!;
      var trailing = '';
      while (url.isNotEmpty && '.,;:!?)'.contains(url[url.length - 1])) {
        trailing = url[url.length - 1] + trailing;
        url = url.substring(0, url.length - 1);
      }
      final recognizer = TapGestureRecognizer()..onTap = () => onOpenUrl(url);
      recognizers.add(recognizer);
      spans.add(TextSpan(
        text: url,
        style: linkStyle,
        mouseCursor: SystemMouseCursors.click,
        recognizer: recognizer,
      ));
      if (trailing.isNotEmpty) spans.add(TextSpan(text: trailing));
    }
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor)));
  }
  return spans;
}
