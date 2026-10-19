import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:wahl_app/models/party_comparison.dart';
import 'package:wahl_app/services/source_quote_match.dart';
import 'package:wahl_app/services/verified_pdf_location.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'typography and explicit omissions retain original highlight offsets',
    () {
      const text = 'Wir fördern Kinder-\nbetreuung, Gesundheit und Forschung.';
      final ranges = sourceQuoteRanges(
        text,
        'Wir fördern Kinderbetreuung … Forschung.',
      );
      expect(ranges.map((r) => text.substring(r.$1, r.$2)), [
        'Wir fördern Kinder-\nbetreuung',
        'Forschung',
      ]);
      expect(
        sourceQuoteRanges(text, 'Wir fördern kostenlose Kinderbetreuung'),
        isEmpty,
      );
      expect(sourceQuoteRanges(text, ''), isEmpty);
      expect(
        sourceQuoteRanges(
          'Straße und ﬂexible Arbeit',
          'STRASSE und flexible Arbeit',
        ),
        isNotEmpty,
      );
    },
  );

  test(
    'all 364 citations have loadable originals and verified destinations',
    () async {
      final raw =
          jsonDecode(
                File(
                  'assets/data/party_comparison_2025.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final data = PartyComparisonData.fromJson(raw);
      final sources = {for (final s in data.sources) s.id: s};
      final registry =
          (jsonDecode(
                    File(
                      'backend/data/comparison_sources/index.json',
                    ).readAsStringSync(),
                  )
                  as Map<String, dynamic>)['sources']
              as Map<String, dynamic>;
      final files = <String, Uint8List>{};
      final documents = <String, PdfDocument>{};
      addTearDown(() {
        for (final document in documents.values) {
          document.dispose();
        }
      });
      expect(data.excerpts.length, 364);
      for (final quote in data.excerpts) {
        final url = quote.sourceUrl ?? sources[quote.sourceId]!.url;
        final label = '${quote.sourceId}/${quote.topicId}: ${quote.text}';
        expect(registry.containsKey(url), isTrue, reason: label);
        final entry = registry[url] as Map<String, dynamic>;
        final bytes = files.putIfAbsent(
          url,
          () => File(
            'backend/data/comparison_sources/${entry['file']}',
          ).readAsBytesSync(),
        );
        if (entry['kind'] == 'pdf') {
          final location = await verifiedPdfLocation(url, quote.text, bytes);
          expect(location, isNotNull, reason: label);
          expect(location!.page, quote.pdfPage, reason: label);
          final annotations = pdfQuoteAnnotations(location.bounds);
          expect(
            annotations.map((a) => a.pageNumber).toSet(),
            location.bounds.map((b) => b.pageNumber).toSet(),
            reason: label,
          );
          final document = documents.putIfAbsent(
            url,
            () => PdfDocument(inputBytes: bytes),
          );
          expect(
            location.page,
            inInclusiveRange(1, document.pages.count),
            reason: label,
          );
          for (final line in location.bounds) {
            final size = document.pages[line.pageNumber - 1].size;
            expect(line.bounds.width, greaterThan(0), reason: label);
            expect(line.bounds.height, greaterThan(0), reason: label);
            expect(
              line.bounds.right,
              lessThanOrEqualTo(size.width + 1),
              reason: label,
            );
            expect(
              line.bounds.bottom,
              lessThanOrEqualTo(size.height + 1),
              reason: label,
            );
          }
        } else {
          final web = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          final blocks = (web['blocks'] as List).cast<Map<String, dynamic>>();
          expect(
            blocks.any(
              (b) =>
                  sourceQuoteRanges(b['text'] as String, quote.text).isNotEmpty,
            ),
            isTrue,
            reason: label,
          );
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('changed PDF bytes never receive stale verified annotations', () async {
    final raw =
        jsonDecode(
              File('assets/data/party_comparison_2025.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final data = PartyComparisonData.fromJson(raw);
    final quote = data.excerpts.first;
    final source = data.sources.firstWhere((s) => s.id == quote.sourceId);
    expect(
      await verifiedPdfLocation(
        source.url,
        quote.text,
        Uint8List.fromList([1, 2, 3]),
      ),
      isNull,
    );
    expect(
      await verifiedPdfLocation(
        source.url,
        'not a verified quote',
        Uint8List(0),
      ),
      isNull,
    );
  });
}
