import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../services/comparison_pdf_service.dart';
import '../services/source_quote_match.dart';

class SourceWebScreen extends StatefulWidget {
  const SourceWebScreen({
    super.key,
    required this.url,
    required this.title,
    required this.quote,
  });

  final String url;
  final String title;
  final String quote;

  @override
  State<SourceWebScreen> createState() => _SourceWebScreenState();
}

class _SourceWebScreenState extends State<SourceWebScreen> {
  late Future<Map<String, dynamic>> _document;
  final _target = GlobalKey();
  bool _positioned = false;

  String tr(BuildContext context, String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  @override
  void initState() {
    super.initState();
    _document = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final uri = comparisonPdfUri(widget.url, viaBackend: true);
    final response = await http
        .get(
          uri.replace(
            path: '${uri.path.substring(0, uri.path.lastIndexOf('/'))}/source',
          ),
        )
        .timeout(const Duration(seconds: 30));
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw ComparisonPdfException(
        data['message'] as String? ?? 'Quelle nicht verfügbar.',
      );
    }
    return data;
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
      // Keep the unchanged original URL available even without a browser handler.
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'Originalwebseite', 'Original website', 'الموقع الأصلي')),
        content: SelectableText(widget.url),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr(dialogContext, 'Schließen', 'Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            IconButton(
              onPressed: _openOriginal,
              icon: const Icon(Icons.open_in_new),
              tooltip: tr(context, 'Originalwebseite öffnen', 'Open original website', 'فتح الموقع الأصلي'),
            ),
          ],
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _document,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr(
                        context,
                        'Die Originalquelle konnte nicht geladen werden.',
                        'The original source could not be loaded.', 'تعذّر تحميل المصدر الأصلي.',
                      )),
                      const SizedBox(height: 8),
                      Text(
                        snapshot.error.toString(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => setState(() {
                          _positioned = false;
                          _document = _load();
                        }),
                        child: Text(tr(context, 'Erneut versuchen', 'Try again', 'إعادة المحاولة')),
                      ),
                      TextButton(
                        onPressed: _openOriginal,
                        child: Text(tr(
                          context,
                          'Originalwebseite öffnen',
                          'Open original website', 'فتح الموقع الأصلي',
                        )),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data!;
            final blocks = (data['blocks'] as List).cast<Map<String, dynamic>>();
            var target = -1;
            final matches = <int, List<(int, int)>>{};
            for (var i = 0; i < blocks.length; i++) {
              final ranges = sourceQuoteRanges(
                blocks[i]['text'] as String,
                widget.quote,
              );
              if (ranges.isNotEmpty) {
                matches[i] = ranges;
                if (target < 0) target = i;
              }
            }
            if (target >= 0 && !_positioned) {
              _positioned = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final targetContext = _target.currentContext;
                if (mounted && targetContext != null) {
                  Scrollable.ensureVisible(targetContext, alignment: 0.25);
                }
              });
            }
            return Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Text(
                    target >= 0
                        ? tr(
                            context,
                            'Die zitierte Textstelle ist gelb markiert. · Lesefassung der Originalwebseite',
                            'The quoted passage is highlighted in yellow. · Reader-friendly version of the original website', 'تم تمييز المقطع المقتبس باللون الأصفر. · نسخة سهلة القراءة من الموقع الأصلي',
                          )
                        : tr(
                            context,
                            'Das Zitat wurde nicht gefunden. Die Originalwebseite wird trotzdem angezeigt.',
                            'The quote was not found. The original website is still displayed.', 'لم يُعثر على الاقتباس. سيظل الموقع الأصلي معروضًا.',
                          ),
                  ),
                ),
                Expanded(
                  child: ColoredBox(
                    color: const Color(0xFF262626),
                    child: SingleChildScrollView(
                      child: Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 800),
                          color: Colors.white,
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                data['title'] as String? ?? widget.title,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '${tr(context, 'Originalquelle', 'Original source', 'المصدر الأصلي')}: ${widget.url}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                              const SizedBox(height: 24),
                              for (var i = 0; i < blocks.length; i++)
                                Padding(
                                  key: i == target ? _target : null,
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Text.rich(
                                    _paragraph(
                                      blocks[i]['text'] as String,
                                      matches[i] ?? [],
                                    ),
                                    style: TextStyle(
                                      color: Colors.black87,
                                      height: 1.6,
                                      fontSize: (blocks[i]['tag'] as String)
                                              .startsWith('h')
                                          ? 20
                                          : 16,
                                      fontWeight: (blocks[i]['tag'] as String)
                                              .startsWith('h')
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

  TextSpan _paragraph(String text, List<(int, int)> ranges) {
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final (start, end) in ranges) {
      spans.add(TextSpan(text: text.substring(cursor, start)));
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: const TextStyle(backgroundColor: Colors.yellow),
        ),
      );
      cursor = end;
    }
    spans.add(TextSpan(text: text.substring(cursor)));
    return TextSpan(children: spans);
  }
}
