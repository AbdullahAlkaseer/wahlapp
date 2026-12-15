import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wahl_app/models/party_comparison.dart';
import 'package:wahl_app/screens/party_comparison_screen.dart';
import 'package:wahl_app/screens/source_pdf_screen.dart';
import 'package:wahl_app/screens/source_web_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PartyComparisonData data;

  setUpAll(() {
    data = PartyComparisonData.fromJson(
      jsonDecode(
            File('assets/data/party_comparison_2025.json').readAsStringSync(),
          )
          as Map<String, dynamic>,
    );
  });

  test(
    'contains the 29 participating parties with valid source references',
    () {
      expect(data.parties.length, 29);
      expect(data.parties.map((p) => p.id).toSet().length, 29);
      expect(data.party('cdu').sourceId, data.party('csu').sourceId);
      for (final party in data.parties) {
        expect(data.source(party).url, startsWith('https://'));
      }
      for (final excerpt in data.excerpts) {
        expect(excerpt.text.trim(), isNotEmpty);
        expect(excerpt.locator.trim(), isNotEmpty);
        expect(data.topics.any((t) => t.id == excerpt.topicId), isTrue);
      }
    },
  );

  test('topic search supports aliases, umlauts and the entered typo', () {
    final selected = [data.party('spd'), data.party('afd')];
    for (final query in ['Migranten', 'migratnten', 'ASYL', 'Fluechtlinge']) {
      expect(
        data.topics
            .where((t) => data.matches(t, query, selected))
            .map((t) => t.id),
        contains('migration'),
      );
    }
    expect(
      data.topics
          .where((t) => data.matches(t, 'mietpreisentwicklung', selected))
          .map((t) => t.id),
      contains('housing'),
    );
    expect(
      data.topics.where((t) => data.matches(t, 'xyz123', selected)),
      isEmpty,
    );
  });

  test('every topic is translated and found in each language', () {
    final selected = [data.party('spd'), data.party('afd')];
    for (final topic in data.topics) {
      expect(topic.titleFor('en'), isNot(topic.title), reason: topic.id);
      expect(topic.titleFor('ar'), isNot(topic.title), reason: topic.id);
    }
    for (final query in ['refugees', 'اللاجئين', 'لاجئين']) {
      expect(
        data.topics
            .where((t) => data.matches(t, query, selected))
            .map((t) => t.id),
        contains('migration'),
        reason: query,
      );
    }
  });

  test('search hits point at the original spelling', () {
    List<String> hits(String text, String query) => [
      for (final m in comparisonMatches(text, query))
        text.substring(m.start, m.end),
    ];
    expect(hits('Für Flüchtlinge.', 'fluechtlinge'), ['Flüchtlinge']);
    expect(hits('Mehr Straßen', 'strass'), ['Straß']);
    expect(hits('Miete und Mietpreise', 'miet MIETE'), ['Miete', 'Miet']);
    expect(hits('Miete', ''), isEmpty);
  });

  test(
    'reads explicitly labelled PDF pages without guessing printed pages',
    () {
      ProgramExcerpt parse(String locator, {int? page}) =>
          ProgramExcerpt.fromJson({
            'sourceId': 'spd',
            'topicId': 'education',
            'text': 'Zitat',
            'kind': 'Originalzitat',
            'locator': locator,
            'pdfPage': page,
          });
      expect(parse('PDF-Seite 14 · Bildung').pdfPage, 14);
      expect(parse('PDF-Seite 14 · Bildung', page: 15).pdfPage, 15);
      expect(parse('Gedruckte Seite 14').pdfPage, isNull);
      expect(parse('Keine Seitenangabe').pdfPage, isNull);
    },
  );

  test('PDF link uses physical page rather than printed page', () {
    final topic = data.topics.firstWhere((t) => t.id == 'migration');
    final quote = data.quotes(data.party('afd'), topic).single;
    expect(
      quote.sourceUri(data.source(data.party('afd'))).fragment,
      'page=101',
    );
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    Size size = const Size(900, 1500),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        // The expected texts are German; without this the app renders English.
        locale: const Locale('de'),
        supportedLocales: const [Locale('de')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: PartyComparisonScreen(data: data),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('search filters topics and clearing restores them', (
    tester,
  ) async {
    await pumpScreen(tester);
    final search = find.byKey(const Key('topic-search'));
    await tester.ensureVisible(search);
    await tester.enterText(search, 'Migranten');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('topic-migration')), findsOneWidget);
    expect(find.byKey(const Key('topic-housing')), findsNothing);
    await tester.enterText(search, 'xyz123');
    await tester.pumpAndSettle();
    expect(find.text('Keine passenden Themen'), findsOneWidget);
    await tester.tap(find.byTooltip('Suche löschen'));
    await tester.pumpAndSettle();
    expect(find.text('12 Themen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a hit inside a quote opens the topic and can be closed', (
    tester,
  ) async {
    await pumpScreen(tester);
    final search = find.byKey(const Key('topic-search'));
    await tester.ensureVisible(search);
    await tester.enterText(search, 'Mietpreisentwicklung');
    await tester.pumpAndSettle();
    expect(find.text('Im Original lesen'), findsWidgets);
    final topic = find.byKey(const Key('topic-housing'));
    await tester.ensureVisible(topic);
    await tester.tap(topic);
    await tester.pumpAndSettle();
    expect(find.text('Im Original lesen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('party picker searches all 29 and prevents identical selection', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('select-left-party')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('party-search')), 'WerteUnion');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('party-option-werteunion')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('select-left-party')),
        matching: find.text('WerteUnion'),
      ),
      findsWidgets,
    );
    await tester.tap(find.byKey(const Key('select-left-party')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('party-search')), 'AfD');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('party-option-afd')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('select-left-party')),
        matching: find.text('AfD'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('select-right-party')),
        matching: find.text('WerteUnion'),
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow screen and large text remain usable', (tester) async {
    await pumpScreen(tester, size: const Size(320, 900), scale: 1.7);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const Key('topic-search')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('topic-search')), 'Asyl');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('topic-migration')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('source tab shows the correct shared programme and provenance', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.tap(find.text('Quellen'));
    await tester.pumpAndSettle();
    expect(find.text('Die Programme hinter den Zitaten'), findsOneWidget);
    expect(find.text('Gemeinsames Wahlprogramm 2025 · CDU/CSU'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'original opens internal PDF with complete quote and physical page',
    (tester) async {
      await pumpScreen(tester);
      final topic = data.topics.firstWhere((t) => t.id == 'migration');
      final source = data.source(data.party('spd'));
      final quote = data.quotes(data.party('spd'), topic).first;
      final button = find.text('Im Original lesen').first;
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final screen = tester.widget<SourcePdfScreen>(
        find.byType(SourcePdfScreen),
      );
      expect(screen.url, quote.sourceUrl ?? source.url);
      expect(screen.pdfPage, quote.pdfPage);
      expect(screen.quote, quote.text);
      await tester.pumpAndSettle();
      expect(find.textContaining('HTTP 400'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '2019 original stays unchanged and opens highlighted web reader',
    (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byKey(const Key('select-left-party')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('party-search')),
        'Die PARTEI',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('party-option-partei')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('topic-search')),
        'demokratie',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('topic-democracy')));
      await tester.pumpAndSettle();
      // A search hit inside a quote opens the topic by itself.
      if (find.text('Im Original lesen').evaluate().isEmpty) {
        await tester.tap(find.byKey(const Key('topic-democracy')));
        await tester.pumpAndSettle();
      }
      final button = find.text('Im Original lesen').first;
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final screen = tester.widget<SourceWebScreen>(
        find.byType(SourceWebScreen),
      );
      expect(screen.url, 'https://www.die-partei.de/2019/04/07/ordaaaaaaaaar/');
      expect(screen.quote, 'Facebook fairstattlichen!');
      expect(screen.title, contains('2019'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('render comparison previews', (tester) async {
    if (!const bool.fromEnvironment('SAVE_COMPARISON_PREVIEW')) return;
    final font = File('C:/Windows/Fonts/segoeui.ttf');
    if (font.existsSync()) {
      final loader = FontLoader('ComparisonPreview')
        ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
      await loader.load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final size in [const Size(1200, 1600), const Size(390, 2000)]) {
      final boundaryKey = GlobalKey();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'ComparisonPreview'),
            home: PartyComparisonScreen(data: data),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/comparison-${size.width.toInt()}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
