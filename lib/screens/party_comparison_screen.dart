import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/party_comparison.dart';
import 'source_pdf_screen.dart';
import 'source_web_screen.dart';


String tr(BuildContext context, String de, String en, String ar) {
  final language = Localizations.localeOf(context).languageCode;
  if (language == 'ar') return ar;
  if (language == 'en') return en;
  return de;
}


String localizedComparisonTopic(BuildContext context, ComparisonTopic topic) {
  if (Localizations.localeOf(context).languageCode != 'ar') return topic.title;
  const arabicTitles = {
    'migration': 'الهجرة',
    'education': 'التعليم',
    'economy': 'الاقتصاد',
    'housing': 'السكن',
    'health': 'الصحة',
    'climate': 'المناخ',
    'social': 'الشؤون الاجتماعية',
    'security': 'الأمن',
    'foreign': 'السياسة الخارجية',
    'democracy': 'الديمقراطية',
    'family': 'الأسرة',
  };
  return arabicTitles[topic.id] ?? topic.title;
}

const _ink = Color(0xFFF5F8FF);
const _muted = Color(0xFFB4C4DC);
const _teal = Color(0xFF79B8FF);
const _line = Color(0xFF34445E);
const _paper = Color(0xFF0B1930);
const _card = Color(0xFF192A43);

class PartyComparisonScreen extends StatefulWidget {
  const PartyComparisonScreen({super.key, this.data});
  final PartyComparisonData? data;

  @override
  State<PartyComparisonScreen> createState() => _PartyComparisonScreenState();
}

class _PartyComparisonScreenState extends State<PartyComparisonScreen> {
  late Future<PartyComparisonData> _future;
  final _search = TextEditingController();
  String _leftId = 'spd';
  String _rightId = 'afd';
  String _query = '';
  int _filter = 0;
  bool _sourcesTab = false;
  final Set<String> _expanded = {'migration'};

  @override
  void initState() {
    super.initState();
    _future = widget.data == null
        ? PartyComparisonData.load()
        : Future.value(widget.data);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _resetSearch() {
    _search.clear();
    setState(() {
      _query = '';
      _filter = 0;
    });
  }

  Future<void> _openSource(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep the exact source accessible when no external handler is available.
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'Quelle öffnen', 'Open source', 'فتح المصدر')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(context, 'Der Link konnte nicht automatisch geöffnet werden. Du kannst ihn kopieren und im Browser öffnen.', 'The link could not be opened automatically. You can copy it and open it in your browser.', 'تعذّر فتح الرابط تلقائيًا. يمكنك نسخه وفتحه في المتصفح.'),
            ),
            const SizedBox(height: 12),
            SelectableText(uri.toString()),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'Schließen', 'Close', 'إغلاق')),
          ),
          FilledButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: uri.toString()));
              Navigator.pop(context);
            },
            child: Text(tr(context, 'Link kopieren', 'Copy link', 'نسخ الرابط')),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseParty(PartyComparisonData data, bool left) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: _card,
      builder: (context) =>
          _PartyPicker(data: data, selected: left ? _leftId : _rightId),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (left) {
        if (result == _rightId) _rightId = _leftId;
        _leftId = result;
      } else {
        if (result == _leftId) _leftId = _rightId;
        _rightId = result;
      }
    });
  }

  void _showMethod(PartyComparisonData data) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: _card,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(context, 'So entsteht der Vergleich', 'How this comparison is made', 'كيف أُعدّت هذه المقارنة'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                tr(context, 'Die Auswahl umfasst die 29 Parteien, die 2025 mit Landeslisten zur Bundestagswahl antraten. Die Reihenfolge folgt der Liste der Bundeswahlleiterin. Nicht jede Partei war in jedem Bundesland wählbar.', 'The selection includes the 29 parties that contested the 2025 federal election with state lists. The order follows the Federal Returning Officer’s list. Not every party was on the ballot in every state.', 'يشمل الاختيار 29 حزبًا شاركت بقوائم على مستوى الولايات في الانتخابات الاتحادية لعام 2025. ويستند الترتيب إلى قائمة الهيئة الاتحادية المشرفة على الانتخابات. لم تكن جميع الأحزاب متاحة للتصويت في كل ولاية.'),
              ),
              const SizedBox(height: 14),
              Text(
                tr(context, 'Gezeigt werden ausgewählte kurze Originalzitate und ausdrücklich gekennzeichnete Originalüberschriften. Auszüge sind keine vollständige Darstellung eines Programms. Die Auswahl und die Zuordnung zu Themen sind redaktionell; es gibt keine Bewertung oder Wahlempfehlung.', 'Selected short original quotations and clearly marked original headings are shown. Excerpts do not represent a complete manifesto. Selection and topic classification are editorial; no ratings or voting recommendations are provided.', 'تُعرض اقتباسات أصلية قصيرة مختارة وعناوين أصلية موضّحة بوضوح. ولا تمثل المقتطفات عرضًا كاملًا للبرامج. اختيار النصوص وتصنيفها حسب الموضوع قرار تحريري؛ ولا توجد تقييمات أو توصيات انتخابية.'),
              ),
              const SizedBox(height: 14),
              Text(
                tr(context, 'Wortlaut und Schreibweise bleiben erhalten. Nur PDF-Zeilenumbrüche und Trennungen am Zeilenende werden aufgelöst. Bei Satzfragmenten steht „Auszug“. Den Zusammenhang findest du über „Im Original lesen“.', 'Original wording and spelling are preserved. Only PDF line breaks and end-of-line hyphenation are removed. Sentence fragments are marked as excerpts. Use “Read original” for the full context.', 'يُحافظ على النص الأصلي وطريقة كتابته. ولا تُعدّل إلا فواصل الأسطر والواصلة في نهاية السطر في ملفات PDF. وتُوسم أجزاء الجمل بأنها «مقتطف». يمكنك الاطلاع على السياق الكامل عبر «قراءة الأصل».'),
              ),
              const SizedBox(height: 14),
              Text(
                tr(context, 'Fehlt ein Zitat, bedeutet das ausschließlich: Hier wurde noch keines erfasst. Es bedeutet nicht, dass die Partei dazu keine Position hat. Grundsatzprogramme und Wahlaufrufe sind gesondert bezeichnet.', 'If a quotation is missing, this only means none has been recorded here yet. It does not mean the party has no position on the topic. General manifestos and election appeals are labeled separately.', 'إذا لم يظهر اقتباس، فهذا يعني فقط أنه لم يُسجّل اقتباس هنا بعد، ولا يعني أن الحزب ليس لديه موقف من الموضوع. وتُميّز البرامج الأساسية والنداءات الانتخابية على حدة.'),
              ),
              const SizedBox(height: 14),
              Text(
                tr(context, 'Seitenlinks verwenden die PDF-Seitenzählung. Gedruckte Seitenzahlen können davon abweichen; die Fundstelle nennt beides, soweit geprüft. PDF-Zitate öffnen sich direkt innerhalb der App; Webseiten im Browser.', 'Page links use PDF page numbering. Printed page numbers may differ; references include both where verified. PDF quotes open in the app; websites open in the browser.', 'تستخدم روابط الصفحات ترقيم صفحات ملف PDF. وقد تختلف أرقام الصفحات المطبوعة؛ ويُذكر كلاهما عند التحقق منهما. تُفتح اقتباسات PDF داخل التطبيق، وتُفتح صفحات الويب في المتصفح.'),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => _openSource(Uri.parse(data.rosterUrl)),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(tr(context, 'Amtliche Parteienliste', 'Official party list', 'القائمة الرسمية للأحزاب')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: _paper,
        cardColor: _card,
        canvasColor: _paper,
        textTheme: Theme.of(context).textTheme.apply(bodyColor: _ink, displayColor: _ink),
        iconTheme: const IconThemeData(color: _muted),
        inputDecorationTheme: const InputDecorationTheme(hintStyle: TextStyle(color: _muted), labelStyle: TextStyle(color: _muted), prefixIconColor: _muted, suffixIconColor: _muted),
        colorScheme: ColorScheme.fromSeed(
          seedColor: _teal,
          brightness: Brightness.dark,
        ),
        dividerColor: _line,
      ),
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            tr(context, 'Parteienvergleich', 'Party comparison', 'مقارنة الأحزاب'),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
          ),
          foregroundColor: _ink,
          backgroundColor: _paper,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
        ),
        body: FutureBuilder<PartyComparisonData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.article_outlined,
                        size: 40,
                        color: _muted,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr(context, 'Die Vergleichsdaten konnten nicht geladen werden.', 'Comparison data could not be loaded.', 'تعذّر تحميل بيانات المقارنة.'),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => setState(() {
                          _future = PartyComparisonData.load();
                        }),
                        child: Text(tr(context, 'Erneut versuchen', 'Try again', 'إعادة المحاولة')),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return Center(child: CircularProgressIndicator());
            }
            return _content(snapshot.data!);
          },
        ),
      ),
    );
  }

  Widget _content(PartyComparisonData data) {
    final left = data.party(_leftId);
    final right = data.party(_rightId);
    final topics = data.topics.where((topic) {
      if (!data.matches(topic, _query, [left, right])) return false;
      final count = [
        left,
        right,
      ].where((p) => data.quotes(p, topic).isNotEmpty).length;
      return _filter == 0 || (_filter == 1 ? count > 0 : count == 2);
    }).toList();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(
          key: const PageStorageKey('comparison-scroll'),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _hero(data),
            const SizedBox(height: 24),
            Row(
              children: [
                _tab(
                  tr(context, 'Vergleich', 'Comparison', 'المقارنة'),
                  Icons.compare_arrows_rounded,
                  !_sourcesTab,
                  () => setState(() => _sourcesTab = false),
                ),
                const SizedBox(width: 10),
                _tab(
                  tr(context, 'Quellen', 'Sources', 'المصادر'),
                  Icons.library_books_outlined,
                  _sourcesTab,
                  () => setState(() => _sourcesTab = true),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_sourcesTab) ...[
              Text(
                tr(context, 'Die Programme hinter den Zitaten', 'The manifestos behind the quotes', 'البرامج وراء الاقتباسات'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(context, 'Originalquellen aller 29 Parteien. Dokumentart und Versionshinweise stehen direkt an der Quelle.', 'Original sources for all 29 parties. Document type and version notes are shown alongside each source.', 'المصادر الأصلية لجميع الأحزاب الـ29. يظهر نوع المستند وملاحظات الإصدار بجانب كل مصدر.'),
                style: TextStyle(color: _muted, height: 1.5),
              ),
              const SizedBox(height: 16),
              for (final party in data.parties) _sourceCard(data, party),
            ] else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth >= 300 &&
                      constraints.maxWidth < 600 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 18;
                  final first = _partyCard(data, left, true, compact: compact);
                  final second = _partyCard(
                    data,
                    right,
                    false,
                    compact: compact,
                  );
                  final swap = IconButton.filledTonal(
                    tooltip: tr(context, 'Parteien tauschen', 'Swap parties', 'تبديل الحزبين'),
                    onPressed: () => setState(() {
                      final previous = _leftId;
                      _leftId = _rightId;
                      _rightId = previous;
                    }),
                    icon: const Icon(Icons.swap_horiz_rounded),
                  );
                  if (compact) {
                    return Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: first),
                            const SizedBox(width: 12),
                            Expanded(child: second),
                          ],
                        ),
                        const SizedBox(height: 8),
                        swap,
                      ],
                    );
                  }
                  if (constraints.maxWidth < 520) {
                    return Column(
                      children: [
                        first,
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: swap,
                        ),
                        second,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: first),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: swap,
                      ),
                      Expanded(child: second),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              if (left.sourceId == right.sourceId)
                _Notice(
                  icon: Icons.link,
                  text:
                      tr(context, 'CDU und CSU haben ein gemeinsames Wahlprogramm. Deshalb erscheinen hier dieselben Originalstellen.', 'CDU and CSU share a joint election manifesto. That is why the same original passages appear here.', 'لدى حزبي CDU وCSU برنامج انتخابي مشترك، ولذلك تظهر المقاطع الأصلية نفسها هنا.'),
                ),
              _Notice(
                icon: Icons.format_quote_rounded,
                text:
                    tr(context, 'Ausgewählte Originalzitate, keine Zusammenfassungen. Die Erfassung ist noch nicht vollständig. Öffne die Quelle für den gesamten Zusammenhang.', 'Selected original quotes, not summaries. Coverage is not yet complete. Open the source for full context.', 'اقتباسات أصلية مختارة وليست ملخصات. لم يكتمل جمع الاقتباسات بعد. افتح المصدر للاطلاع على السياق الكامل.'),
              ),
              const SizedBox(height: 24),
              TextField(
                key: const Key('topic-search'),
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                style: const TextStyle(color: _ink),
                decoration: InputDecoration(
                  hintText: tr(context, 'Thema suchen, z. B. Migranten oder Miete', 'Search topics, e.g. migration or rent', 'ابحث عن موضوع، مثل الهجرة أو الإيجار'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr(context, 'Suche löschen', 'Clear search', 'مسح البحث'),
                          onPressed: _resetSearch,
                          icon: const Icon(Icons.close),
                        ),
                  filled: true,
                  fillColor: _card,
                  contentPadding: const EdgeInsets.all(18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: _line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: _line),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final entry in [
                    tr(context, 'Alle Themen', 'All topics', 'جميع المواضيع'),
                    tr(context, 'Mit Zitaten', 'With quotes', 'مع اقتباسات'),
                    tr(context, 'Beide mit Zitaten', 'Both with quotes', 'اقتباسات من الحزبين'),
                  ].asMap().entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _filter == entry.key,
                      onSelected: (_) => setState(() => _filter = entry.key),
                      showCheckmark: false,
                      selectedColor: const Color(0xFF1B426C),
                      side: BorderSide(
                        color: _filter == entry.key ? _teal : _line,
                      ),
                      labelStyle: TextStyle(
                        color: _filter == entry.key ? _ink : _muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _query.isEmpty ? tr(context, 'Themen im Vergleich', 'Topics compared', 'المواضيع قيد المقارنة') : tr(context, 'Suchergebnisse', 'Search results', 'نتائج البحث'),
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  _Pill(text: tr(context, '${topics.length} Themen', '${topics.length} topics', '${topics.length} موضوعًا'), color: _muted),
                ],
              ),
              const SizedBox(height: 14),
              if (topics.isEmpty) _emptyResults(),
              for (final topic in topics) _topicCard(data, topic, left, right),
            ],
            const SizedBox(height: 20),
            Center(
              child: TextButton.icon(
                onPressed: () => _showMethod(data),
                icon: const Icon(Icons.info_outline, size: 18),
                label: Text(tr(context, 'Quellen & Auswahl erklärt', 'Sources & methodology', 'شرح المصادر ومنهجية الاختيار')),
              ),
            ),
            Center(
              child: Text(
                tr(context, 'Programmbasis: Bundestagswahl 2025', 'Manifesto basis: 2025 federal election', 'البرامج المعتمدة: الانتخابات الاتحادية 2025'),
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero(PartyComparisonData data) => Container(
    padding: const EdgeInsets.all(26),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF142B46), Color(0xFF164D60)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(26),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Pill(text: tr(context, 'BUNDESTAGSWAHL 2025', 'FEDERAL ELECTION 2025', 'الانتخابات الاتحادية 2025'), color: Colors.white, dark: true),
            _Pill(text: tr(context, '29 PARTEIEN', '29 PARTIES', '29 حزبًا'), color: Colors.white, dark: true),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          tr(context, 'Eigene Meinung.\nOriginale Quellen.', 'Your own opinion.\nOriginal sources.', 'رأيك أنت.\nمصادر أصلية.'),
          style: TextStyle(
            fontSize: 32,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          tr(context, 'Zwei Parteien. Ein Thema. Lies selbst, was in ihren Programmen steht.', 'Two parties. One topic. Read what their manifestos actually say.', 'حزبان، وموضوع واحد. اقرأ بنفسك ما تقوله برامجهما.'),
          style: TextStyle(fontSize: 16, height: 1.5, color: Color(0xFFDEECF2)),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 20,
          runSpacing: 10,
          children: [
            _heroStat(
              Icons.grid_view_rounded,
              tr(context, '${data.topics.length} Themenbereiche', '${data.topics.length} topic areas', '${data.topics.length} مجالًا موضوعيًا'),
            ),
            _heroStat(
              Icons.format_quote_rounded,
              tr(context, '${data.excerpts.length} Kurzzitate', '${data.excerpts.length} short quotes', '${data.excerpts.length} اقتباسًا قصيرًا'),
            ),
            _heroStat(Icons.link_rounded, tr(context, 'Quellen direkt öffnen', 'Open sources directly', 'فتح المصادر مباشرة')),
          ],
        ),
      ],
    ),
  );

  Widget _heroStat(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: const Color(0xFF8EE1D4)),
      const SizedBox(width: 7),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(color: Color(0xFFDEECF2), fontSize: 12),
        ),
      ),
    ],
  );

  Widget _tab(String title, IconData icon, bool selected, VoidCallback onTap) =>
      Expanded(
        child: Material(
          color: selected ? const Color(0xFF174A9C) : _card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: selected ? _ink : _muted, size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: selected ? _ink : _muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _partyCard(
    PartyComparisonData data,
    ComparisonParty party,
    bool left, {
    bool compact = false,
  }) {
    final covered = data.topics
        .where((t) => data.quotes(party, t).isNotEmpty)
        .length;
    return Material(
      color: _card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: _line),
      ),
      child: InkWell(
        key: Key(left ? 'select-left-party' : 'select-right-party'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => _chooseParty(data, left),
        child: Padding(
          padding: EdgeInsets.all(compact ? 14 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                left ? tr(context, 'ERSTE PARTEI', 'FIRST PARTY', 'الحزب الأول') : tr(context, 'ZWEITE PARTEI', 'SECOND PARTY', 'الحزب الثاني'),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                  color: _muted,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _PartyMark(party: party, size: compact ? 14 : 28),
                  SizedBox(width: compact ? 8 : 12),
                  Expanded(
                    child: Text(
                      party.name,
                      style: TextStyle(
                        fontSize: compact ? 19 : 23,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  const Icon(Icons.unfold_more_rounded, color: _muted),
                ],
              ),
              if (!compact) ...[
                const SizedBox(height: 12),
                Text(
                  party.fullName,
                  style: const TextStyle(color: _muted, height: 1.4),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                compact
                    ? tr(context, '$covered/${data.topics.length} Themen belegt', '$covered/${data.topics.length} topics covered', '$covered/${data.topics.length} موضوعًا موثقًا')
                    : tr(context, 'Zitate zu $covered von ${data.topics.length} Themen', 'Quotes for $covered of ${data.topics.length} topics', 'اقتباسات حول $covered من أصل ${data.topics.length} موضوعًا'),
                style: const TextStyle(
                  fontSize: 12,
                  color: _teal,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topicCard(
    PartyComparisonData data,
    ComparisonTopic topic,
    ComparisonParty left,
    ComparisonParty right,
  ) {
    final open = _expanded.contains(topic.id);
    final count = [
      left,
      right,
    ].where((p) => data.quotes(p, topic).isNotEmpty).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('topic-${topic.id}'),
              onTap: () => setState(() {
                if (open) {
                  _expanded.remove(topic.id);
                } else {
                  _expanded.add(topic.id);
                }
              }),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: const Color(0xFF243A5A),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(_topicIcon(topic.id), color: _teal, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            localizedComparisonTopic(context, topic),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            count == 0
                                ? tr(context, 'Quellen verfügbar · Zitate noch offen', 'Sources available · quotes pending', 'المصادر متاحة · الاقتباسات لم تُضف بعد')
                                : tr(context, 'Zitate für $count von 2 Parteien', 'Quotes for $count of 2 parties', 'اقتباسات لـ$count من أصل حزبين'),
                            style: const TextStyle(fontSize: 12, color: _muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      open
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: _muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final a = _quoteColumn(data, topic, left);
                  final b = _quoteColumn(data, topic, right);
                  if (constraints.maxWidth < 620) {
                    return Column(children: [a, const SizedBox(height: 14), b]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: a),
                      const SizedBox(width: 16),
                      Expanded(child: b),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quoteColumn(
    PartyComparisonData data,
    ComparisonTopic topic,
    ComparisonParty party,
  ) {
    final quotes = data.quotes(party, topic);
    final source = data.source(party);
    final noPosition = data.noPosition(party, topic);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF14233B),
        borderRadius: BorderRadius.circular(16),
        border: Border(top: BorderSide(color: Color(party.color), width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PartyMark(party: party, size: 10),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  party.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${source.kind} · ${source.year ?? tr(context, "Stand nicht gesichert", "Date unverified", "التاريخ غير مؤكد")}',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 20),
          if (quotes.isEmpty) ...[
            const Icon(Icons.article_outlined, color: _muted, size: 26),
            const SizedBox(height: 10),
            Text(
              noPosition == null
                  ? tr(context, 'Hier fehlen uns noch geprüfte Zitate.', 'Verified quotes are not yet available here.', 'لا تتوفر هنا اقتباسات تم التحقق منها بعد.')
                  : tr(context, 'Keine konkrete öffentliche Position gefunden.', 'No specific public position found.', 'لم يُعثر على موقف علني محدد.'),
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              noPosition?.reason ??
                  tr(context, 'Unsere Erfassung ist für dieses Thema noch unvollständig. Daraus lässt sich keine Aussage über die Position der Partei ableiten. Im verlinkten Programm kannst du selbst nachlesen.', 'Our coverage of this topic is still incomplete. No conclusion about the party’s position can be drawn from this. Read the linked manifesto for yourself.', 'تغطيتنا لهذا الموضوع غير مكتملة بعد. لا يمكن استنتاج موقف الحزب من ذلك. يمكنك قراءة البرنامج المرتبط بنفسك.'),
              style: const TextStyle(color: _muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            _sourceButton(Uri.parse(source.url), tr(context, 'Programm öffnen', 'Open manifesto', 'فتح البرنامج')),
          ],
          for (final quote in quotes) ...[
            _Pill(text: quote.kind, color: _teal),
            const SizedBox(height: 12),
            SelectableText(
              '„${quote.text}“',
              style: const TextStyle(
                fontSize: 19,
                height: 1.55,
                fontWeight: FontWeight.w500,
                color: _ink,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              quote.locator,
              style: const TextStyle(fontSize: 12, color: _muted, height: 1.5),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () {
                final url = quote.sourceUrl ?? source.url;
                final original = data.sources
                    .where((s) => s.url == url)
                    .firstOrNull;
                final title =
                    original?.title ??
                    (url.contains('/2019/')
                        ? 'Originalquelle 2019 · ${party.name}'
                        : 'Originalquelle · ${party.name}');
                if (!Uri.parse(url).path.toLowerCase().endsWith('.pdf')) {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => SourceWebScreen(
                        url: url,
                        title: title,
                        quote: quote.text,
                      ),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => SourcePdfScreen(
                      url: quote.sourceUrl ?? source.url,
                      pdfPage: quote.pdfPage,
                      quote: quote.text,
                      title: title,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: Text(tr(context, 'Im Original lesen', 'Read original', 'قراءة الأصل')),
            ),
            const SizedBox(height: 8),
          ],
          if (source.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              source.note,
              style: const TextStyle(fontSize: 12, color: _muted, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sourceButton(Uri uri, String label) => TextButton.icon(
    onPressed: () => _openSource(uri),
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
      alignment: Alignment.centerLeft,
    ),
    icon: const Icon(Icons.open_in_new_rounded, size: 16),
    label: Text(label),
  );

  Widget _sourceCard(PartyComparisonData data, ComparisonParty party) {
    final source = data.source(party);
    final count = data.excerpts.where((e) => e.sourceId == source.id).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PartyMark(party: party, size: 16),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  party.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              _Pill(text: tr(context, '$count Zitate', '$count quotes', '$count اقتباسًا'), color: _muted),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            source.title,
            style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            Uri.parse(source.url).host,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          if (source.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              source.note,
              style: const TextStyle(color: _muted, height: 1.5),
            ),
          ],
          const SizedBox(height: 8),
          _sourceButton(Uri.parse(source.url), tr(context, 'Originalquelle öffnen', 'Open original source', 'فتح المصدر الأصلي')),
        ],
      ),
    );
  }

  Widget _emptyResults() => Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: _card,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: [
        const Icon(Icons.search_off_rounded, size: 40, color: _muted),
        const SizedBox(height: 14),
        Text(
          tr(context, 'Keine passenden Themen', 'No matching topics', 'لا توجد مواضيع مطابقة'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr(context, 'Versuche einen anderen Suchbegriff oder zeige alle Themen an.', 'Try another search term or display all topics.', 'جرّب عبارة بحث أخرى أو اعرض جميع المواضيع.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _resetSearch,
          child: Text(tr(context, 'Alle Themen anzeigen', 'Show all topics', 'عرض جميع المواضيع')),
        ),
      ],
    ),
  );
}

class _PartyPicker extends StatefulWidget {
  const _PartyPicker({required this.data, required this.selected});
  final PartyComparisonData data;
  final String selected;

  @override
  State<_PartyPicker> createState() => _PartyPickerState();
}

class _PartyPickerState extends State<_PartyPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final parties = widget.data.parties
        .where(
          (p) => normalizeComparisonSearch(
            '${p.name} ${p.fullName}',
          ).contains(normalizeComparisonSearch(_query.trim())),
        )
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  tr(context, 'Partei auswählen', 'Select party', 'اختيار حزب'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              Text(
                tr(context, '29 Parteien · Bundestagswahl 2025', '29 parties · 2025 federal election', '29 حزبًا · الانتخابات الاتحادية 2025'),
                style: TextStyle(color: _muted),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: TextField(
                  key: const Key('party-search'),
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: tr(context, 'Name oder Abkürzung suchen', 'Search name or abbreviation', 'ابحث عن الاسم أو الاختصار'),
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Expanded(
                child: parties.isEmpty
                    ? Center(child: Text(tr(context, 'Keine Partei gefunden.', 'No party found.', 'لم يُعثر على أي حزب.')))
                    : ListView.builder(
                        itemCount: parties.length,
                        itemBuilder: (context, index) {
                          final party = parties[index];
                          return ListTile(
                            key: Key('party-option-${party.id}'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 6,
                            ),
                            leading: _PartyMark(party: party, size: 18),
                            title: Text(
                              party.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(party.fullName),
                            trailing: party.id == widget.selected
                                ? const Icon(Icons.check_circle, color: _teal)
                                : null,
                            onTap: () => Navigator.pop(context, party.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PartyMark extends StatelessWidget {
  const _PartyMark({required this.party, this.size = 28});
  final ComparisonParty party;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Color(party.color),
      borderRadius: BorderRadius.circular(size * .3),
    ),
  );
}

class _Pill extends StatelessWidget {
  _Pill({required this.text, required this.color, this.dark = false});
  final String text;
  final Color color;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: dark ? const Color(0xFF315267) : color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: .3,
        color: color,
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  _Notice({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: _teal),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, height: 1.55, color: _muted),
          ),
        ),
      ],
    ),
  );
}

IconData _topicIcon(String id) => switch (id) {
  'migration' => Icons.public_rounded,
  'education' => Icons.school_outlined,
  'economy' => Icons.work_outline_rounded,
  'housing' => Icons.home_outlined,
  'health' => Icons.health_and_safety_outlined,
  'climate' => Icons.energy_savings_leaf_outlined,
  'social' => Icons.volunteer_activism_outlined,
  'security' => Icons.shield_outlined,
  'foreign' => Icons.language_rounded,
  'democracy' => Icons.how_to_vote_outlined,
  'family' => Icons.family_restroom_rounded,
  _ => Icons.pets_outlined,
};
