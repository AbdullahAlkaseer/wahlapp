import 'dart:convert';

import 'package:http/http.dart' as http;

class ElectionResultsService {
  static const String baseUrl =
      'http://127.0.0.1:5000';

  Future<Map<String, dynamic>> loadResults({
    String electionId = 'btw_2025',
  }) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/elections/$electionId/results',
      ),
    );

    Map<String, dynamic> data;

    try {
      data = Map<String, dynamic>.from(
        jsonDecode(response.body),
      );
    } catch (_) {
      throw Exception(
        'Der Server hat eine ungültige Antwort geliefert.',
      );
    }

    if (response.statusCode != 200 ||
        data['success'] != true) {
      throw Exception(
        data['message']?.toString() ??
            'Die Wahlergebnisse konnten nicht geladen werden.',
      );
    }

    return data;
  }
}