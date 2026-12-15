import 'dart:convert';

import 'package:flutter/services.dart';

class ComparisonParty {
  const ComparisonParty({
    required this.id,
    required this.name,
    required this.fullName,
    required this.color,
    required this.sourceId,
  });
  final String id;
  final String name;
  final String fullName;
  final int color;
  final String sourceId;

  factory ComparisonParty.fromJson(Map<String, dynamic> json) =>
      ComparisonParty(
        id: json['id'] as String,
        name: json['name'] as String,
        fullName: json['fullName'] as String,
        color: int.parse('FF${json['color']}', radix: 16),
        sourceId: json['sourceId'] as String,
      );
}

class ComparisonSource {
  const ComparisonSource({
    required this.id,
    required this.url,
    required this.title,
    required this.kind,
    required this.year,
    required this.note,
    required this.checkedOn,
  });
  final String id;
  final String url;
  final String title;
  final String kind;
  final int? year;
  final String note;
  final String checkedOn;

  factory ComparisonSource.fromJson(Map<String, dynamic> json) =>
      ComparisonSource(
        id: json['id'] as String,
        url: json['url'] as String,
        title: json['title'] as String,
        kind: json['kind'] as String,
        year: json['year'] as int?,
        note: json['note'] as String,
        checkedOn: json['checkedOn'] as String,
      );
}

class ComparisonTopic {
  const ComparisonTopic({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.keywords,
    this.titleEn,
    this.titleAr,
    this.keywordsEn = '',
    this.keywordsAr = '',
  });
  final String id;
  final String title;
  final String subtitle;
  final String keywords;
  final String? titleEn;
  final String? titleAr;
  final String keywordsEn;
  final String keywordsAr;

  /// [title] is German and the fallback for missing translations.
  String titleFor(String languageCode) => switch (languageCode) {
    'en' => titleEn ?? title,
    'ar' => titleAr ?? title,
    _ => title,
  };

  factory ComparisonTopic.fromJson(Map<String, dynamic> json) =>
      ComparisonTopic(
        id: json['id'] as String,
        title: json['title'] as String,
        subtitle: json['subtitle'] as String,
        keywords: json['keywords'] as String,
        titleEn: json['titleEn'] as String?,
        titleAr: json['titleAr'] as String?,
        keywordsEn: json['keywordsEn'] as String? ?? '',
        keywordsAr: json['keywordsAr'] as String? ?? '',
      );
}

class ProgramExcerpt {
  const ProgramExcerpt({
    required this.sourceId,
    required this.topicId,
    required this.text,
    required this.locator,
    required this.kind,
    this.pdfPage,
    this.sourceUrl,
  });
  final String sourceId;
  final String topicId;
  final String text;
  final String locator;
  final String kind;

  /// One-based physical PDF page, not necessarily the printed page number.
  final int? pdfPage;
  final String? sourceUrl;

  factory ProgramExcerpt.fromJson(Map<String, dynamic> json) => ProgramExcerpt(
    sourceId: json['sourceId'] as String,
    topicId: json['topicId'] as String,
    text: json['text'] as String,
    locator: json['locator'] as String,
    kind: json['kind'] as String,
    pdfPage:
        json['pdfPage'] as int? ??
        int.tryParse(
          RegExp(
                r'PDF-Seite\s+(\d+)',
                caseSensitive: false,
              ).firstMatch(json['locator'] as String)?.group(1) ??
              '',
        ),
    sourceUrl: json['sourceUrl'] as String?,
  );

  Uri sourceUri(ComparisonSource source) => Uri.parse(
    sourceUrl ?? source.url,
  ).replace(fragment: pdfPage == null ? null : 'page=$pdfPage');
}

class ComparisonNoPosition {
  const ComparisonNoPosition({
    required this.sourceId,
    required this.topicId,
    required this.reason,
  });
  final String sourceId;
  final String topicId;
  final String reason;

  factory ComparisonNoPosition.fromJson(Map<String, dynamic> json) =>
      ComparisonNoPosition(
        sourceId: json['sourceId'] as String,
        topicId: json['topicId'] as String,
        reason: json['reason'] as String,
      );
}

/// [value] in searchable form. For every character of [text], [starts] and
/// [ends] give the place in [value] it came from, so hits can be highlighted.
({String text, List<int> starts, List<int> ends}) _fold(String value) {
  const single = {
    'ä': 'a', 'ö': 'o', 'ü': 'u', 'ß': 'ss',
    'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ة': 'ه', 'ى': 'ي',
  };
  // Arabic vowel marks, the stretching stroke and soft hyphens are ignored.
  final ignored = RegExp('[\u064B-\u065F\u0670\u0640\u00AD]');
  final text = StringBuffer();
  final starts = <int>[];
  final ends = <int>[];
  for (var i = 0; i < value.length; i++) {
    var char = value[i].toLowerCase();
    var end = i + 1;
    if (ignored.hasMatch(char)) continue;
    // German umlauts written out: ae, oe, ue.
    if ('aou'.contains(char) &&
        end < value.length &&
        value[end].toLowerCase() == 'e') {
      end++;
    }
    char = single[char] ?? char;
    for (var j = 0; j < char.length; j++) {
      text.write(char[j]);
      starts.add(i);
      ends.add(end);
    }
    i = end - 1;
  }
  return (text: text.toString(), starts: starts, ends: ends);
}

String normalizeComparisonSearch(String value) => _fold(value).text;

List<String> _searchWords(String query) => normalizeComparisonSearch(query)
    .split(RegExp(r'\s+'))
    // The Arabic article is written onto the word; search without it.
    .map((word) => word.length > 3 && word.startsWith('ال') ? word.substring(2) : word)
    .where((word) => word.isNotEmpty)
    .toList();

/// Parts of [text] that match a word of [query], in order and without overlaps.
/// Single letters are not highlighted.
List<({int start, int end})> comparisonMatches(String text, String query) {
  final folded = _fold(text);
  final found = <({int start, int end})>[];
  for (final word in _searchWords(query).where((word) => word.length > 1)) {
    for (
      var at = folded.text.indexOf(word);
      at >= 0;
      at = folded.text.indexOf(word, at + word.length)
    ) {
      found.add((
        start: folded.starts[at],
        end: folded.ends[at + word.length - 1],
      ));
    }
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  final merged = <({int start, int end})>[];
  for (final range in found) {
    if (merged.isNotEmpty && range.start <= merged.last.end) {
      final last = merged.removeLast();
      merged.add((
        start: last.start,
        end: range.end > last.end ? range.end : last.end,
      ));
    } else {
      merged.add(range);
    }
  }
  return merged;
}

class PartyComparisonData {
  PartyComparisonData({
    required this.parties,
    required this.sources,
    required this.topics,
    required this.excerpts,
    required this.noPositions,
    required this.rosterUrl,
  });
  final List<ComparisonParty> parties;
  final List<ComparisonSource> sources;
  final List<ComparisonTopic> topics;
  final List<ProgramExcerpt> excerpts;
  final List<ComparisonNoPosition> noPositions;
  final String rosterUrl;

  static Future<PartyComparisonData> load() async =>
      PartyComparisonData.fromJson(
        jsonDecode(
              await rootBundle.loadString(
                'assets/data/party_comparison_2025.json',
              ),
            )
            as Map<String, dynamic>,
      );

  factory PartyComparisonData.fromJson(Map<String, dynamic> json) {
    final data = PartyComparisonData(
      parties: (json['parties'] as List)
          .map((e) => ComparisonParty.fromJson(e as Map<String, dynamic>))
          .toList(),
      sources: (json['sources'] as List)
          .map((e) => ComparisonSource.fromJson(e as Map<String, dynamic>))
          .toList(),
      topics: (json['topics'] as List)
          .map((e) => ComparisonTopic.fromJson(e as Map<String, dynamic>))
          .toList(),
      excerpts: (json['excerpts'] as List)
          .map((e) => ProgramExcerpt.fromJson(e as Map<String, dynamic>))
          .toList(),
      noPositions: ((json['noPositions'] as List?) ?? const [])
          .map((e) => ComparisonNoPosition.fromJson(e as Map<String, dynamic>))
          .toList(),
      rosterUrl: json['rosterUrl'] as String,
    );
    final sourceIds = data.sources.map((s) => s.id).toSet();
    final topicIds = data.topics.map((t) => t.id).toSet();
    if (data.parties.map((p) => p.id).toSet().length != data.parties.length ||
        sourceIds.length != data.sources.length ||
        topicIds.length != data.topics.length ||
        data.parties.any((p) => !sourceIds.contains(p.sourceId)) ||
        data.sources.any((s) => Uri.tryParse(s.url)?.scheme != 'https') ||
        data.excerpts.any(
          (e) =>
              !sourceIds.contains(e.sourceId) ||
              !topicIds.contains(e.topicId) ||
              e.text.trim().isEmpty ||
              e.locator.trim().isEmpty ||
              (e.pdfPage != null && e.pdfPage! < 1),
        ) ||
        data.noPositions.any(
          (e) =>
              !sourceIds.contains(e.sourceId) ||
              !topicIds.contains(e.topicId) ||
              e.reason.trim().isEmpty,
        )) {
      throw const FormatException('Ungültiger Vergleichsdatensatz');
    }
    return data;
  }

  ComparisonParty party(String id) => parties.firstWhere((p) => p.id == id);
  ComparisonSource source(ComparisonParty party) =>
      sources.firstWhere((s) => s.id == party.sourceId);
  List<ProgramExcerpt> quotes(ComparisonParty party, ComparisonTopic topic) =>
      excerpts
          .where((e) => e.sourceId == party.sourceId && e.topicId == topic.id)
          .toList();

  ComparisonNoPosition? noPosition(
    ComparisonParty party,
    ComparisonTopic topic,
  ) {
    for (final item in noPositions) {
      if (item.sourceId == party.sourceId && item.topicId == topic.id) {
        return item;
      }
    }
    return null;
  }

  bool matches(
    ComparisonTopic topic,
    String query,
    List<ComparisonParty> selected,
  ) {
    final text = normalizeComparisonSearch(
      [
        topic.title,
        topic.titleEn ?? '',
        topic.titleAr ?? '',
        topic.subtitle,
        topic.keywords,
        topic.keywordsEn,
        topic.keywordsAr,
        for (final party in selected)
          ...quotes(party, topic).map((e) => e.text),
      ].join(' '),
    );
    return _searchWords(query).every(text.contains);
  }
}
