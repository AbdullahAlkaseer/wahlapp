import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:wahl_app/services/pdf_quote_matcher.dart';

void main() {
  test(
    'wrong page hints resolve nearby before an identical contents entry',
    () async {
      final source = PdfDocument();
      addTearDown(source.dispose);
      final font = PdfStandardFont(PdfFontFamily.helvetica, 12);
      source.pages.add().graphics.drawString(
        'Wohnraum schaffen',
        font,
        bounds: const Rect.fromLTWH(20, 20, 450, 30),
      );
      for (var i = 0; i < 3; i++) {
        source.pages.add();
      }
      source.pages.add().graphics.drawString(
        'Wohnraum schaffen',
        font,
        bounds: const Rect.fromLTWH(20, 20, 450, 30),
      );
      final document = PdfDocument(inputBytes: source.saveSync());
      addTearDown(document.dispose);
      final bounds = await findPdfQuoteInDocument(
        document,
        'Wohnraum schaffen',
        preferredPage: 4,
      );
      expect(bounds, isNotEmpty);
      expect(bounds.first.pageNumber, 5);
    },
  );

  test(
    'preferred uppercase heading wins over mixed-case table of contents',
    () async {
      final source = PdfDocument();
      addTearDown(source.dispose);
      final font = PdfStandardFont(PdfFontFamily.helvetica, 12);
      source.pages.add().graphics.drawString(
        'Zuwanderung wieder national regeln',
        font,
        bounds: const Rect.fromLTWH(20, 20, 450, 30),
      );
      source.pages.add().graphics.drawString(
        'ZUWANDERUNG WIEDER NATIONAL REGELN',
        font,
        bounds: const Rect.fromLTWH(20, 20, 450, 30),
      );
      final document = PdfDocument(inputBytes: source.saveSync());
      addTearDown(document.dispose);
      final bounds = await findPdfQuoteInDocument(
        document,
        'Zuwanderung wieder national regeln',
        preferredPage: 2,
      );
      expect(bounds, isNotEmpty);
      expect(bounds.first.pageNumber, 2);
    },
  );

  test('explicit omissions mark only exact quoted fragments', () {
    final source = PdfDocument();
    addTearDown(source.dispose);
    source.pages.add().graphics.drawString(
      'Anfang ausgelassene Worte und Ende.',
      PdfStandardFont(PdfFontFamily.helvetica, 12),
      bounds: const Rect.fromLTWH(20, 20, 450, 30),
    );
    final document = PdfDocument(inputBytes: source.saveSync());
    addTearDown(document.dispose);
    for (final quote in ['Anfang ... Ende.', 'Anfang … Ende.']) {
      final matches = findPdfQuote(document, 1, quote);
      expect(matches.length, 2);
      expect(matches.first.bounds.right, lessThan(matches.last.bounds.left));
    }
    expect(findPdfQuote(document, 1, 'Anfang ... falsches Ende.'), isEmpty);
    expect(findPdfQuote(document, 1, 'Ende. ... Anfang'), isEmpty);
    expect(findPdfQuote(document, 1, '...'), isEmpty);
  });

  test(
    'full quote spans PDF lines and line-end hyphenation with exact bounds',
    () {
      final document = PdfDocument();
      addTearDown(document.dispose);
      final page = document.pages.add();
      final font = PdfStandardFont(PdfFontFamily.helvetica, 12);
      page.graphics.drawString(
        'Vorsatz Wir begegnen ihr auf allen Ebenen verantwor-',
        font,
        bounds: const Rect.fromLTWH(20, 20, 500, 20),
      );
      page.graphics.drawString(
        'tungsvoll mit Humanität und Ordnung. Nachsatz',
        font,
        bounds: const Rect.fromLTWH(20, 45, 500, 20),
      );
      final loaded = PdfDocument(inputBytes: document.saveSync());
      addTearDown(loaded.dispose);
      final matches = findPdfQuote(
        loaded,
        1,
        'Wir begegnen ihr auf allen Ebenen verantwortungsvoll mit Humanität und Ordnung.',
      );
      expect(matches.length, 2);
      expect(matches.first.bounds.left, greaterThan(20));
      final lines = PdfTextExtractor(loaded).extractTextLines();
      expect(matches.last.bounds.right, lessThan(lines.last.bounds.right));
      expect(
        findPdfQuote(loaded, 1, 'Wir begegnen ihr mit anderen Worten.'),
        isEmpty,
      );
      expect(findPdfQuote(loaded, 0, 'Wir'), isEmpty);
      expect(findPdfQuote(loaded, 2, 'Wir'), isEmpty);
      expect(findPdfQuote(loaded, 1, '  '), isEmpty);
    },
  );

  test(
    'document search recovers missing and incorrect page metadata',
    () async {
      final document = PdfDocument();
      addTearDown(document.dispose);
      document.pages.add();
      document.pages.add().graphics.drawString(
        'Eine genaue Aussage mit gelber Markierung.',
        PdfStandardFont(PdfFontFamily.helvetica, 12),
        bounds: const Rect.fromLTWH(20, 20, 450, 30),
      );
      final loaded = PdfDocument(inputBytes: document.saveSync());
      addTearDown(loaded.dispose);
      for (final preferred in <int?>[null, 1, 99]) {
        final matches = await findPdfQuoteInDocument(
          loaded,
          'Eine genaue Aussage mit gelber Markierung.',
          preferredPage: preferred,
        );
        expect(matches, isNotEmpty);
        expect(matches.first.pageNumber, 2);
      }
      expect(await findPdfQuoteInDocument(loaded, 'Nicht vorhanden.'), isEmpty);
      expect(
        await findPdfQuoteInDocument(
          loaded,
          'Eine genaue Aussage',
          shouldStop: () => true,
        ),
        isEmpty,
      );
    },
  );

  const path = String.fromEnvironment('LIVE_PDF_PATH');
  test(
    'live SPD quotes recover missing and wrong page locations',
    () async {
      final data =
          jsonDecode(
                File(
                  'assets/data/party_comparison_2025.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final document = PdfDocument(inputBytes: File(path).readAsBytesSync());
      addTearDown(document.dispose);
      const expected = {
        'migration': 54,
        'education': 15,
        'economy': 66,
        'housing': 20,
        'health': 28,
        'climate': 54,
        'social': 66,
        'security': 42,
        'democracy': 40,
        'family': 26,
      };
      for (final entry in expected.entries) {
        final quote = (data['excerpts'] as List)
            .cast<Map<String, dynamic>>()
            .firstWhere(
              (e) => e['sourceId'] == 'spd' && e['topicId'] == entry.key,
            );
        final matches = await findPdfQuoteInDocument(
          document,
          quote['text'] as String,
          preferredPage: quote['pdfPage'] as int?,
        );
        expect(matches, isNotEmpty, reason: entry.key);
        expect(matches.first.pageNumber, entry.value, reason: entry.key);
      }
    },
    skip: path.isEmpty ? 'Requires the opt-in live SPD download' : false,
  );

  test(
    'live SPD PDF matches the complete dataset quote on page 54',
    () {
      final data =
          jsonDecode(
                File(
                  'assets/data/party_comparison_2025.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final quote = (data['excerpts'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere(
            (e) => e['sourceId'] == 'spd' && e['topicId'] == 'migration',
          );
      final document = PdfDocument(inputBytes: File(path).readAsBytesSync());
      addTearDown(document.dispose);
      final page = quote['pdfPage'] as int;
      final matches = findPdfQuote(document, page, quote['text'] as String);
      expect(page, 54);
      expect(document.pages.count, 68);
      expect(matches.length, 2);
      expect(matches.every((line) => line.pageNumber == page), isTrue);
    },
    skip: path.isEmpty
        ? 'Run after the opt-in backend live download with --dart-define=LIVE_PDF_PATH=build/test-spd.pdf'
        : false,
  );
}
