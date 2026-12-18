import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/widgets/linkified_text.dart';

void main() {
  test('noteSpans splits links, highlights and trailing punctuation', () {
    final spans = noteSpans(
      'See https://example.com/a.pdf. Then ==submit== early.',
      const TextStyle(),
      (_) {},
      [],
    );
    final texts = spans.map((s) => (s as TextSpan).text).toList();
    expect(texts, ['See ', 'https://example.com/a.pdf', '.', ' Then ', 'submit', ' early.']);
    expect((spans[1] as TextSpan).recognizer, isNotNull);
    expect((spans[4] as TextSpan).style?.backgroundColor, isNotNull);
  });
}
