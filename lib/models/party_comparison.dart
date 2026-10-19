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
  });
  final String id;
  final String title;
  final String subtitle;
  final String keywords;

  factory ComparisonTopic.fromJson(Map<String, dynamic> json) =>
      ComparisonTopic(
        id: json['id'] as String,
        title: json['title'] as String,
        subtitle: json['subtitle'] as String,
        keywords: json['keywords'] as String,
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

String normalizeComparisonSearch(String value) => value
    .toLowerCase()
    .replaceAll('ä', 'a')
    .replaceAll('ae', 'a')
    .replaceAll('ö', 'o')
    .replaceAll('oe', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ue', 'u')
    .replaceAll('ß', 'ss');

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
        topic.subtitle,
        topic.keywords,
        for (final party in selected)
          ...quotes(party, topic).map((e) => e.text),
      ].join(' '),
    );
    return normalizeComparisonSearch(
      query,
    ).trim().split(RegExp(r'\s+')).every(text.contains);
  }
}
