import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:wahl_app/services/quote_view.dart';

void main() {
  const page = Rect.fromLTWH(0, 1000, 595, 842);
  const quote = Rect.fromLTWH(56, 1500, 450, 30);

  test('wide screens use the capped reading zoom and center the page', () {
    final view = quoteView(
      viewSize: const Size(1900, 900),
      page: page,
      quote: quote,
    );
    expect(view.zoom, maxReadingZoom);
    expect(view.center.dx, page.center.dx);
    // The quote starts one third below the upper edge of the view.
    expect(
      (quote.top - (view.center.dy - 450 / view.zoom)) * view.zoom,
      closeTo(300, 0.01),
    );
  });

  test('phones cut off the margins but keep the whole text column', () {
    final view = quoteView(
      viewSize: const Size(420, 700),
      page: page,
      quote: quote,
    );
    expect(view.zoom, greaterThan(420 / page.width));
    expect(view.center.dx, page.center.dx);
    expect(page.width * textColumnShare * view.zoom, closeTo(420, 0.01));
  });

  test('landscape pages on phones zoom to the quoted column', () {
    final view = quoteView(
      viewSize: const Size(420, 700),
      page: const Rect.fromLTWH(0, 0, 1190, 842),
      quote: const Rect.fromLTWH(650, 300, 400, 30),
    );
    expect(view.center.dx, 850);
    expect(400 * view.zoom, lessThanOrEqualTo(420));
  });

  test('without a quote the top of the page is shown', () {
    final view = quoteView(viewSize: const Size(800, 800), page: page);
    expect(view.center.dy - 400 / view.zoom, closeTo(page.top, 0.01));
  });
}
