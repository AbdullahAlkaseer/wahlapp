import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:wahl_app/models/party_comparison.dart';
import 'package:wahl_app/services/pdf_quote_matcher.dart';
import 'package:wahl_app/services/verified_pdf_location.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const directory = String.fromEnvironment('PDF_AUDIT_DIR');
  // Physical pages verified against original PDFs on 19 October 2026.
  const verifiedPages = <int, int>{
    316: 5, // werteunion / migration
    317: 9, // werteunion / education
    321: 7, // werteunion / climate
    325: 5, // werteunion / family
    360: 8, // bp / health
    211: 5, // bp / education
    212: 3, // bp / economy
    214: 6, // bp / climate
    215: 8, // bp / social
    217: 4, // bp / democracy
    219: 10, // bp / animals
    290: 36, // bsw / migration
    291: 2, // bsw / education
    292: 21, // bsw / economy
    293: 28, // bsw / housing
    294: 26, // bsw / health
    295: 3, // bsw / climate
    296: 22, // bsw / social
    297: 3, // bsw / security
    299: 43, // bsw / democracy
    300: 31, // bsw / family
    301: 20, // bsw / animals
    278: 45, // bd / migration
    279: 27, // bd / education
    280: 22, // bd / economy
    281: 26, // bd / housing
    282: 57, // bd / health
    283: 36, // bd / climate
    284: 55, // bd / social
    285: 66, // bd / security
    286: 68, // bd / foreign
    287: 10, // bd / democracy
    288: 62, // bd / family
    289: 43, // bd / animals
    12: 129, // gruene / migration
    17: 38, // gruene / climate
    104: 8, // basis / foreign
    105: 16, // basis / democracy
    107: 29, // basis / animals
    304: 41, // mera / education
    305: 7, // mera / economy
    306: 29, // mera / housing
    307: 31, // mera / housing
    309: 13, // mera / climate
    311: 65, // mera / security
    312: 71, // mera / foreign
    313: 54, // mera / democracy
    314: 38, // mera / family
    145: 86, // volt / education
    148: 123, // volt / health
    150: 102, // volt / social
    151: 32, // volt / security
    153: 17, // volt / democracy
    73: 86, // fw / education
    74: 18, // fw / economy
    75: 85, // fw / housing
    76: 71, // fw / health
    77: 47, // fw / climate
    79: 47, // fw / security
    81: 47, // fw / democracy
    82: 11, // fw / family
    83: 31, // fw / animals
    36: 103, // afd / migration
    37: 159, // afd / education
    38: 57, // afd / economy
    39: 38, // afd / housing
    40: 29, // afd / health
    41: 58, // afd / climate
    43: 119, // afd / security
    44: 87, // afd / foreign
    120: 46, // todenhoefer / migration
    121: 45, // todenhoefer / education
    123: 67, // todenhoefer / housing
    124: 74, // todenhoefer / health
    125: 99, // todenhoefer / climate
    126: 73, // todenhoefer / social
    128: 46, // todenhoefer / foreign
    130: 68, // todenhoefer / family
    49: 9, // cdu / education
    52: 9, // cdu / health
    54: 35, // cdu / social
    57: 10, // cdu / democracy
    109: 2, // partei / education
    110: 2, // partei / economy
    112: 2, // partei / health
    113: 2, // partei / climate
    114: 1, // partei / social
    115: 2, // partei / security
    236: 32, // menschlichewelt / health
    242: 21, // menschlichewelt / family
    243: 17, // menschlichewelt / animals
    157: 19, // oedp / education
    166: 24, // oedp / family
    167: 39, // oedp / animals
    187: 4, // pdh / migration
    189: 4, // pdh / economy
    192: 4, // pdh / climate
    193: 4, // pdh / social
    194: 5, // pdh / security
    195: 4, // pdh / foreign
    196: 5, // pdh / democracy
    197: 4, // pdh / family
    198: 4, // pdh / animals
    0: 54, // spd / migration
    1: 15, // spd / education
    2: 66, // spd / economy
    3: 20, // spd / housing
    4: 28, // spd / health
    5: 54, // spd / climate
    6: 66, // spd / social
    7: 42, // spd / security
    9: 40, // spd / democracy
    10: 26, // spd / family
    168: 75, // ssw / migration
  };
  test(
    'all confirmed party quotes match their recorded physical PDF pages',
    () async {
      final data =
          jsonDecode(
                File(
                  'assets/data/party_comparison_2025.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final excerpts = (data['excerpts'] as List).cast<Map<String, dynamic>>();
      final sources = {
        for (final source
            in (data['sources'] as List).cast<Map<String, dynamic>>())
          source['id'] as String: source['url'] as String,
      };
      final manifest =
          jsonDecode(File('$directory/manifest.json').readAsStringSync())
              as Map<String, dynamic>;
      final documents = <String, PdfDocument>{};
      addTearDown(() {
        for (final document in documents.values) {
          document.dispose();
        }
      });
      for (final entry in verifiedPages.entries) {
        final quote = ProgramExcerpt.fromJson(excerpts[entry.key]);
        final label = '${quote.sourceId}/${quote.topicId} (index ${entry.key})';
        expect(quote.pdfPage, entry.value, reason: label);
        final url = quote.sourceUrl ?? sources[quote.sourceId]!;
        final download = (manifest['documents'] as List)
            .cast<Map<String, dynamic>>()
            .firstWhere((row) => row['url'] == url);
        expect(
          download['path'],
          isNotNull,
          reason: '$label: ${download['error']}',
        );
        final document = documents.putIfAbsent(
          url,
          () => PdfDocument(
            inputBytes: File(download['path'] as String).readAsBytesSync(),
          ),
        );
        final extractedBounds = findPdfQuote(document, entry.value, quote.text);
        // Some fonts expose no usable Syncfusion glyphs on the actual chapter
        // page. The viewer uses integrity-bound original glyph locations there.
        final verified = extractedBounds.isEmpty
            ? await verifiedPdfLocation(
                url,
                quote.text,
                File(download['path'] as String).readAsBytesSync(),
              )
            : null;
        final bounds = extractedBounds.isNotEmpty
            ? extractedBounds
            : verified?.bounds ?? [];
        expect(bounds, isNotEmpty, reason: label);
        expect(
          bounds.every(
            (line) => line.pageNumber == entry.value && !line.bounds.isEmpty,
          ),
          isTrue,
          reason: label,
        );
      }
    },
    skip: directory.isEmpty
        ? 'Opt-in: download PDFs using backend/scripts/audit_comparison_pdf_sources.py and set PDF_AUDIT_DIR'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
