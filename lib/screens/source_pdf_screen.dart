import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart' show PdfTextLine;
import 'package:url_launcher/url_launcher.dart';

import '../services/comparison_pdf_service.dart';
import '../services/pdf_quote_matcher.dart';
import '../services/quote_view.dart';
import '../services/verified_pdf_location.dart';

class SourcePdfScreen extends StatefulWidget {
  const SourcePdfScreen({
    super.key,
    required this.url,
    required this.quote,
    required this.title,
    this.pdfPage,
  });
  final String url;
  final String quote;
  final String title;
  final int? pdfPage;

  @override
  State<SourcePdfScreen> createState() => _SourcePdfScreenState();
}

class _SourcePdfScreenState extends State<SourcePdfScreen> {
  String tr(String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  final _controller = PdfViewerController();
  late Future<Uint8List> _bytes;

  /// Highlighted lines in PDF points, measured from the top left of the page.
  List<PdfTextLine> _bounds = const [];
  bool _searching = true;
  bool _ready = false;

  Future<Uint8List> _load() async {
    final bytes = await loadComparisonPdf(widget.url);
    final verified = await verifiedPdfLocation(widget.url, widget.quote, bytes);
    if (verified != null) {
      _bounds = verified.bounds;
      _searching = false;
    } else {
      // Search in the background so that the document is readable right away.
      _search(bytes);
    }
    return bytes;
  }

  Future<void> _search(Uint8List bytes) async {
    var bounds = <PdfTextLine>[];
    sf.PdfDocument? document;
    try {
      document = sf.PdfDocument(inputBytes: bytes);
      bounds = await findPdfQuoteInDocument(
        document,
        widget.quote,
        preferredPage: widget.pdfPage,
        shouldStop: () => !mounted,
      );
    } catch (error) {
      debugPrint('PDF quote extraction failed: $error');
    } finally {
      document?.dispose();
    }
    if (!mounted) return;
    setState(() {
      _bounds = bounds;
      _searching = false;
    });
    _showQuote();
  }

  /// The one place that decides position and zoom, so every source opens alike.
  void _showQuote() {
    if (!mounted || !_ready) return;
    final layouts = _controller.layout.pageLayouts;
    final number = _bounds.isNotEmpty
        ? _bounds.first.pageNumber
        : (widget.pdfPage ?? 1);
    final index = number >= 1 && number <= layouts.length ? number - 1 : 0;
    final page = _controller.pages[index];
    final pageRect = layouts[index];
    final scale = pageRect.width / page.width;

    Rect? quote;
    for (final line in _bounds.where((b) => b.pageNumber == index + 1)) {
      final rect = Rect.fromLTWH(
        pageRect.left + line.bounds.left * scale,
        pageRect.top + line.bounds.top * scale,
        line.bounds.width * scale,
        line.bounds.height * scale,
      );
      quote = quote?.expandToInclude(rect) ?? rect;
    }

    final view = quoteView(
      viewSize: _controller.viewSize,
      page: pageRect,
      quote: quote,
    );
    _controller.goTo(
      _controller.calcMatrixFor(view.center, zoom: view.zoom),
      duration: Duration.zero,
    );
  }

  void _paintQuote(Canvas canvas, Rect pageRect, PdfPage page) {
    final scale = pageRect.width / page.width;
    final paint = Paint()
      ..color = const Color(0xFFFFEB3B)
      // Keeps the black letters black underneath the marker.
      ..blendMode = BlendMode.multiply;
    for (final line in _bounds.where((b) => b.pageNumber == page.pageNumber)) {
      canvas.drawRect(
        Rect.fromLTWH(
          pageRect.left + line.bounds.left * scale,
          pageRect.top + line.bounds.top * scale,
          line.bounds.width * scale,
          line.bounds.height * scale,
        ),
        paint,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _bytes = _load();
  }

  void _retry() {
    setState(() {
      _ready = false;
      _searching = true;
      _bounds = const [];
      _bytes = _load();
    });
  }

  Future<void> _openOriginal() async {
    try {
      if (await launchUrl(
        Uri.parse(widget.url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Retain the exact original URL when no browser is available.
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Originalquelle', 'Original source', 'المصدر الأصلي')),
        content: SelectableText(widget.url),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Schließen', 'Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }

  String get _notice {
    if (widget.quote.trim().isEmpty) {
      return tr('Es ist kein Zitattext hinterlegt.', 'No quote text has been provided.', 'لم يتم توفير نص الاقتباس.');
    }
    if (_searching) {
      return tr('Das vollständige Zitat wird im Dokument gesucht …', 'Searching the document for the full quote …', 'جارٍ البحث عن الاقتباس الكامل في المستند…');
    }
    if (_bounds.isEmpty) {
      return tr('Das genaue Zitat wurde im gesamten Dokument nicht gefunden. Du kannst das Dokument trotzdem lesen. Zeilenumbrüche, Silbentrennungen oder gescannte Seiten können die Suche verhindern.', 'The exact quote was not found in the document. You can still read it. Line breaks, hyphenation, or scanned pages may prevent a match.', 'لم يتم العثور على الاقتباس المطابق في المستند. لا يزال بإمكانك قراءته. قد تمنع فواصل الأسطر أو تقسيم الكلمات أو الصفحات الممسوحة ضوئيًا العثور عليه.');
    }
    return RegExp(r'\.{3}|…').hasMatch(widget.quote)
        ? tr('Die zitierten Textstellen sind gelb markiert.', 'The quoted passages are highlighted in yellow.', 'تم تمييز المقاطع المقتبسة باللون الأصفر.')
        : tr('Das vollständige Zitat ist gelb markiert.', 'The full quote is highlighted in yellow.', 'تم تمييز الاقتباس الكامل باللون الأصفر.');
  }

  Widget _failure(Object error) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 40),
          const SizedBox(height: 12),
          Text(error.toString(), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _retry,
            child: Text(tr('Erneut versuchen', 'Try again', 'إعادة المحاولة')),
          ),
          TextButton(
            onPressed: _openOriginal,
            child: Text(tr('Originalquelle im Browser öffnen', 'Open original source in browser', 'فتح المصدر الأصلي في المتصفح')),
          ),
        ],
      ),
    ),
  );

  Widget _button(IconData icon, String tooltip, VoidCallback onPressed) =>
      IconButton(icon: Icon(icon), tooltip: tooltip, onPressed: onPressed);

  Widget _viewer(Uint8List bytes) => Stack(
    children: [
      Positioned.fill(
        child: PdfViewer.data(
          // The web renderer may take ownership of the buffer it receives.
          Uint8List.fromList(bytes),
          sourceName: widget.url,
          controller: _controller,
          // All page sizes must be known before jumping to a later page.
          useProgressiveLoading: false,
          params: PdfViewerParams(
            backgroundColor: const Color(0xFF262626),
            pagePaintCallbacks: [_paintQuote],
            onViewerReady: (document, controller) {
              _ready = true;
              _showQuote();
            },
            // Window resize or rotation: fit the quote again.
            onViewSizeChanged: (viewSize, oldViewSize, controller) {
              if (oldViewSize == null) return;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _showQuote(),
              );
            },
            errorBannerBuilder: (context, error, stackTrace, documentRef) =>
                _failure(error),
          ),
        ),
      ),
      Positioned(
        right: 16,
        bottom: 16,
        child: Card(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _button(Icons.add, tr('Vergrößern', 'Zoom in', 'تكبير'), () {
                if (_ready) _controller.zoomUp();
              }),
              _button(Icons.remove, tr('Verkleinern', 'Zoom out', 'تصغير'), () {
                if (_ready) _controller.zoomDown();
              }),
              _button(
                Icons.my_location,
                tr('Zurück zum Zitat', 'Back to the quote', 'العودة إلى الاقتباس'),
                _showQuote,
              ),
            ],
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) return _failure(snapshot.error!);
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        return Column(
          children: [
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              padding: const EdgeInsets.all(12),
              child: Text(_notice),
            ),
            Expanded(child: _viewer(snapshot.requireData)),
          ],
        );
      },
    ),
  );
}
