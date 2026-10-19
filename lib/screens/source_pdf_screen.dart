import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../services/pdf_quote_matcher.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/comparison_pdf_service.dart';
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
  VerifiedPdfLocation? _verified;

  Future<Uint8List> _load() async {
    final bytes = await loadComparisonPdf(widget.url);
    _verified = await verifiedPdfLocation(widget.url, widget.quote, bytes);
    // Establish the final layout before the viewer calculates page offsets.
    // Resizing a loaded landscape PDF would otherwise invalidate its first jump.
    if (_verified != null) _normalPageWidth = _verified!.width * 96 / 72;
    return bytes;
  }

  @override
  void initState() {
    super.initState();
    _bytes = _load();
  }

  void _retry() {
    _result?.removeListener(_searchChanged);
    _result = null;
    _searchFinished = false;
    setState(() {
      _loadError = null;
      _pageNotice = null;
      _searchNotice = null;
      _verified = null;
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

  PdfTextSearchResult? _result;
  String? _pageNotice;
  String? _searchNotice;
  String? _loadError;
  bool _searchFinished = false;
  int? _targetPage;
  PdfDocument? _document;
  double _normalPageWidth = 800;

  void _loaded(PdfDocumentLoadedDetails details) {
    if (!mounted) return;
    _document = details.document;
    final verified = _verified;
    final page = verified?.page ?? widget.pdfPage;
    _targetPage =
        page != null && page > 0 && page <= details.document.pages.count
        ? page
        : null;
    // PDF points use 72 units/inch; normal browser size uses 96 CSS pixels/inch.
    _normalPageWidth =
        details.document.pages[(_targetPage ?? 1) - 1].size.width * 96 / 72;
    setState(() {
      _loadError = null;
      _pageNotice = _targetPage == null
          ? tr('Keine gültige PDF-Seite hinterlegt. Das Dokument wird trotzdem angezeigt.', 'No valid PDF page is specified. The document will still be displayed.', 'لم يتم تحديد صفحة PDF صالحة. سيظل المستند معروضًا.')
          : null;
      _searchNotice = tr('Das vollständige Zitat wird im Dokument gesucht …', 'Searching the document for the full quote …', 'جارٍ البحث عن الاقتباس الكامل في المستند…');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Zoom 1 in vertical continuous layout fits the page to the viewport width.
      _controller.zoomLevel = 1;
      if (_targetPage != null) _controller.jumpToPage(_targetPage!);
      if (verified != null &&
          verified.bounds.every(
            (b) => b.pageNumber <= details.document.pages.count,
          )) {
        for (final annotation in pdfQuoteAnnotations(verified.bounds)) {
          _controller.addAnnotation(annotation);
        }
        _searchFinished = true;
        setState(() {
          _pageNotice = null;
          _searchNotice = RegExp(r'\.{3}|…').hasMatch(widget.quote)
              ? tr('Die zitierten Textstellen sind gelb markiert.', 'The quoted passages are highlighted in yellow.', 'تم تمييز المقاطع المقتبسة باللون الأصفر.')
              : tr('Das vollständige Zitat ist gelb markiert.', 'The full quote is highlighted in yellow.', 'تم تمييز الاقتباس الكامل باللون الأصفر.');
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _targetPage != null) {
            _controller.jumpToPage(_targetPage!);
          }
        });
        return;
      }
      if (widget.quote.trim().isEmpty) {
        setState(() => _searchNotice = tr('Es ist kein Zitattext hinterlegt.', 'No quote text has been provided.', 'لم يتم توفير نص الاقتباس.'));
        return;
      }
      _result?.removeListener(_searchChanged);
      _searchFinished = false;
      _result = _controller.searchText(widget.quote);
      _result!.addListener(_searchChanged);
      _searchChanged();
    });
  }

  Future<void> _searchChanged() async {
    final result = _result;
    if (!mounted ||
        _searchFinished ||
        result == null ||
        (!kIsWeb && !result.isSearchCompleted)) {
      return;
    }
    // Web search completes synchronously without setting isSearchCompleted.
    _searchFinished = true;
    var found = result.hasResult;
    final document = _document;
    if (document != null) {
      try {
        final bounds = await findPdfQuoteInDocument(
          document,
          widget.quote,
          preferredPage: _targetPage,
          shouldStop: () => !mounted,
        );
        if (!mounted) return;
        if (bounds.isNotEmpty) {
          _targetPage = bounds.first.pageNumber;
          if (!result.hasResult) {
            for (final annotation in pdfQuoteAnnotations(bounds)) {
              _controller.addAnnotation(annotation);
            }
          }
          found = true;
        } else if (found) {
          // Retain the viewer's search destination if extraction is unavailable.
          _targetPage = null;
        }
      } catch (error) {
        debugPrint('PDF quote extraction failed: $error');
      }
    }
    if (!mounted) return;
    setState(() {
      if (found) _pageNotice = null;
      _searchNotice = found
          ? (RegExp(r'\.{3}|…').hasMatch(widget.quote)
                ? tr('Die zitierten Textstellen sind gelb markiert.', 'The quoted passages are highlighted in yellow.', 'تم تمييز المقاطع المقتبسة باللون الأصفر.')
                : tr('Das vollständige Zitat ist gelb markiert.', 'The full quote is highlighted in yellow.', 'تم تمييز الاقتباس الكامل باللون الأصفر.'))
          : tr('Das genaue Zitat wurde im gesamten Dokument nicht gefunden. Du kannst das Dokument trotzdem lesen. Zeilenumbrüche, Silbentrennungen oder gescannte Seiten können die Suche verhindern.', 'The exact quote was not found in the document. You can still read it. Line breaks, hyphenation, or scanned pages may prevent a match.', 'لم يتم العثور على الاقتباس المطابق في المستند. لا يزال بإمكانك قراءته. قد تمنع فواصل الأسطر أو تقسيم الكلمات أو الصفحات الممسوحة ضوئيًا العثور عليه.');
    });
    // Navigate after the status/layout update, keeping the normal document size.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.zoomLevel = 1;
      if (_targetPage != null) _controller.jumpToPage(_targetPage!);
    });
  }

  @override
  void dispose() {
    _result?.removeListener(_searchChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Column(
      children: [
        if (_pageNotice != null || _searchNotice != null || _loadError != null)
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.all(12),
            child: Text([?_loadError, ?_pageNotice, ?_searchNotice].join('\n')),
          ),
        Expanded(
          child: FutureBuilder<Uint8List>(
            future: _bytes,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 40),
                        const SizedBox(height: 12),
                        Text(
                          snapshot.error.toString(),
                          textAlign: TextAlign.center,
                        ),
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
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return ColoredBox(
                color: const Color(0xFF262626),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: _normalPageWidth),
                    child: SfPdfViewer.memory(
                      snapshot.data!,

                      controller: _controller,
                      initialZoomLevel: 1,
                      pageLayoutMode: PdfPageLayoutMode.continuous,
                      scrollDirection: PdfScrollDirection.vertical,
                      currentSearchTextHighlightColor: const Color(0xAAFFEB3B),
                      otherSearchTextHighlightColor: const Color(0xAAFFEB3B),
                      onDocumentLoaded: _loaded,
                      onDocumentLoadFailed: (details) {
                        if (!mounted) return;
                        setState(() {
                          _loadError =
                              '${tr('Das PDF konnte nicht dargestellt werden', 'The PDF could not be displayed', 'تعذّر عرض ملف PDF')}: ${details.error}. ${details.description}';
                          _searchNotice = null;
                        });
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
