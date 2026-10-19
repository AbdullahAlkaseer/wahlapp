import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

typedef _Character = ({String text, int line, Rect? bounds});

/// Matches the quoted fragments, including explicit omissions, allowing PDF whitespace, line-end
/// hyphenation and typographic ligatures to differ. Coordinates remain attached
/// to the original glyphs so neighbouring words are never highlighted.
List<PdfTextLine> findPdfQuote(PdfDocument document, int page, String quote) {
  if (page < 1 || page > document.pages.count || quote.trim().isEmpty) {
    return [];
  }
  final lines = PdfTextExtractor(
    document,
  ).extractTextLines(startPageIndex: page - 1, endPageIndex: page - 1);
  final characters = <_Character>[];
  void append(String text, int line, Rect? bounds) {
    for (var i = 0; i < text.length; i++) {
      characters.add((text: text[i], line: line, bounds: bounds));
    }
  }

  for (var i = 0; i < lines.length; i++) {
    for (final word in lines[i].wordCollection) {
      if (word.glyphs.isEmpty) {
        append(word.text, i, word.bounds);
      } else {
        for (final glyph in word.glyphs) {
          append(glyph.text, i, glyph.bounds);
        }
      }
      append(' ', i, null);
    }
    append('\n', i, null);
  }
  final fragments = quote
      .split(RegExp(r'\.{3}|…'))
      .map(
        (fragment) => _normalize([
          for (var i = 0; i < fragment.length; i++)
            (text: fragment[i], line: 0, bounds: null),
        ], dehyphenate: true).map((c) => c.text).join().trim(),
      )
      .where((fragment) => fragment.isNotEmpty)
      .toList();
  if (fragments.isEmpty) return [];
  // Explicit omissions may separate exact fragments on the same page. Never
  // highlight the omitted words or accept a merely similar quotation.
  final pattern = RegExp(
    fragments.map(RegExp.escape).join(r'[\s\S]{0,2000}?'),
    caseSensitive: false,
  );
  for (final dehyphenate in [false, true]) {
    final normalized = _normalize(characters, dehyphenate: dehyphenate);
    final text = normalized.map((c) => c.text).join();
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final bounds = <(int, int), Rect>{};
    var cursor = match.start;
    for (var part = 0; part < fragments.length; part++) {
      final fragment = fragments[part];
      final partMatch = RegExp(
        RegExp.escape(fragment),
        caseSensitive: false,
      ).firstMatch(text.substring(cursor, match.end))!;
      final start = cursor + partMatch.start;
      final length = partMatch.end - partMatch.start;
      for (final character in normalized.skip(start).take(length)) {
        final rect = character.bounds;
        if (rect == null || rect.isEmpty) continue;
        bounds.update(
          (part, character.line),
          (old) => old.expandToInclude(rect),
          ifAbsent: () => rect,
        );
      }
      cursor = start + length;
    }
    return [
      for (final entry in bounds.entries)
        PdfTextLine(entry.value, lines[entry.key.$2].text, page),
    ];
  }
  return [];
}

List<_Character> _normalize(
  List<_Character> input, {
  required bool dehyphenate,
}) {
  final raw = input.map((c) => c.text).join();
  final removed = <int>{};
  if (dehyphenate) {
    for (final match in RegExp(
      r'[-\u2010\u00ad][ \t]*\r?\n\s*',
    ).allMatches(raw)) {
      removed.addAll(
        List.generate(match.end - match.start, (i) => match.start + i),
      );
    }
  }
  final output = <_Character>[];
  const ligatures = {'ﬁ': 'fi', 'ﬂ': 'fl', 'ﬀ': 'ff', 'ﬃ': 'ffi', 'ﬄ': 'ffl'};
  for (var i = 0; i < input.length; i++) {
    final character = input[i];
    if (removed.contains(i) || character.text == '\u00ad') continue;
    final whitespace = RegExp(r'\s').hasMatch(character.text);
    if (whitespace) {
      if (output.isNotEmpty && output.last.text != ' ') {
        output.add((text: ' ', line: character.line, bounds: null));
      }
      continue;
    }
    final expanded = ligatures[character.text] ?? character.text;
    for (var j = 0; j < expanded.length; j++) {
      output.add((
        text: expanded[j],
        line: character.line,
        bounds: character.bounds,
      ));
    }
  }
  return output;
}

/// Prefer the recorded location, but recover missing or incorrect page metadata
/// by matching the complete quotation elsewhere in the same original document.
Future<List<PdfTextLine>> findPdfQuoteInDocument(
  PdfDocument document,
  String quote, {
  int? preferredPage,
  bool Function()? shouldStop,
}) async {
  if (quote.trim().isEmpty) return [];
  final pages = List.generate(document.pages.count, (index) => index + 1);
  if (preferredPage != null &&
      preferredPage >= 1 &&
      preferredPage <= document.pages.count) {
    // A printed-page offset is often small. Prefer the nearest real occurrence
    // over an identical heading in the table of contents at the document start.
    pages.sort((a, b) {
      final distance = (a - preferredPage).abs().compareTo(
        (b - preferredPage).abs(),
      );
      return distance != 0 ? distance : a.compareTo(b);
    });
  }
  for (final page in pages) {
    if (shouldStop?.call() == true) return [];
    final match = findPdfQuote(document, page, quote);
    if (match.isNotEmpty) return match;
    // Keep the viewer responsive and allow cancellation when leaving the screen.
    await Future<void>.delayed(Duration.zero);
  }
  return [];
}
