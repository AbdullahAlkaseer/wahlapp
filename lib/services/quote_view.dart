import 'dart:math' as math;
import 'dart:ui';

/// Largest zoom when fitting a page, so text does not get huge on wide screens.
const maxReadingZoom = 1.6;

/// Below this zoom a whole page is too small to read (phones).
const minReadingZoom = 0.9;

/// Part of a portrait page's width that holds the text, without the margins.
const textColumnShare = 0.84;

/// Where to look when a quote is opened. [page] and [quote] are in document
/// coordinates; the result is the point to center and the zoom factor.
({Offset center, double zoom}) quoteView({
  required Size viewSize,
  required Rect page,
  Rect? quote,
}) {
  var zoom = math.min(viewSize.width / page.width, maxReadingZoom);
  var x = page.center.dx;
  if (zoom < minReadingZoom) {
    // Narrow screen: cut off the page margins to get larger text. Landscape
    // pages usually have several columns, so fit the quoted lines there.
    final landscape = page.width > page.height;
    final width = landscape && quote != null
        ? quote.width + 24
        : page.width * textColumnShare;
    zoom = math.max(zoom, math.min(viewSize.width / width, minReadingZoom));
    if (landscape && quote != null) x = quote.center.dx;
  }
  // The quote starts a third of the way down; without a quote, show the top.
  final top = quote == null
      ? page.top
      : quote.top - viewSize.height / zoom / 3;
  return (center: Offset(x, top + viewSize.height / zoom / 2), zoom: zoom);
}
