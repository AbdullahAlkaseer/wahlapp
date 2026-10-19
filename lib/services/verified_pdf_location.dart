import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

/// Glyph bounds refer only to the audited bytes, never to a changed remote PDF.
class VerifiedPdfLocation {
  const VerifiedPdfLocation(this.page, this.bounds, this.width);
  final int page;
  final List<PdfTextLine> bounds;
  final double width;
}

/// Syncfusion annotations belong to one physical page each.
List<HighlightAnnotation> pdfQuoteAnnotations(List<PdfTextLine> bounds) {
  final pages = <int, List<PdfTextLine>>{};
  for (final line in bounds) {
    pages.putIfAbsent(line.pageNumber, () => []).add(line);
  }
  return [
    for (final lines in pages.values)
      HighlightAnnotation(textBoundsCollection: lines)
        ..color = const Color(0xFFFFFF00)
        ..opacity = 0.5
        ..isLocked = true,
  ];
}

Future<Map<String, dynamic>>? _locations;

Future<VerifiedPdfLocation?> verifiedPdfLocation(
  String url,
  String quote,
  Uint8List bytes,
) async {
  try {
    final locations = await (_locations ??= rootBundle
        .loadString('assets/data/party_source_locations.json')
        .then((value) => jsonDecode(value) as Map<String, dynamic>));
    final source = locations[url] as Map<String, dynamic>?;
    final entry = source?[quote] as Map<String, dynamic>?;
    if (entry == null || sha256.convert(bytes).toString() != entry['sha256']) {
      return null;
    }
    final width = (entry['width'] as num).toDouble();
    if (!width.isFinite || width <= 0) return null;
    final bounds = <PdfTextLine>[];
    for (final item in entry['rectangles'] as List) {
      final rect = Rect.fromLTWH(
        (item['x'] as num).toDouble(),
        (item['y'] as num).toDouble(),
        (item['width'] as num).toDouble(),
        (item['height'] as num).toDouble(),
      );
      if (!rect.isFinite ||
          rect.isEmpty ||
          rect.left < 0 ||
          rect.top < 0 ||
          (item['page'] as int) < 1) {
        return null;
      }
      bounds.add(PdfTextLine(rect, quote, item['page'] as int));
    }
    return bounds.isEmpty
        ? null
        : VerifiedPdfLocation(entry['page'] as int, bounds, width);
  } on FormatException {
    return null;
  } on FlutterError {
    return null;
  } on TypeError {
    return null;
  }
}
