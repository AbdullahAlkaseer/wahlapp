
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';

class EncryptedVotingService {
  static const String baseUrl =
      'http://127.0.0.1:5000';

  static const String electionId =
      'btw_2025_test';

  // ==========================================
  // FESTE WAHLKONFIGURATION LADEN
  // ==========================================

  Future<Map<String, dynamic>> getBallotConfiguration({
    required int wahlkreisNummer,
    required String bundesland,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/elections/$electionId/ballot-configuration',
    ).replace(
      queryParameters: {
        'wahlkreis': wahlkreisNummer.toString(),
        'bundesland': bundesland,
      },
    );
    debugPrint('AKTUELLE CONFIG URL: $uri');
    final response = await http.get(uri).timeout(
      const Duration(seconds: 15),
    );

    final data = jsonDecode(response.body);

    if (response.statusCode != 200 ||
        data['success'] != true) {
      throw Exception(
        data['message'] ??
            'Wahlkonfiguration konnte nicht geladen werden.',
      );
    }

    final configuration = Map<String, dynamic>.from(
      data['configuration'],
    );

    if (configuration['electionId'] != electionId ||
        configuration['wahlkreis'] != wahlkreisNummer ||
        configuration['bundesland'] != bundesland) {
      throw Exception('Ungültige Wahlkonfiguration.');
    }

    return configuration;
  }

  // ==========================================
  // FIREBASE TOKEN LADEN
  // ==========================================

  Future<String> _getToken() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Benutzer nicht angemeldet.');
    }

    final token = await user.getIdToken();

    if (token == null || token.isEmpty) {
      throw Exception('Firebase Token fehlt.');
    }

    return token;
  }

  // ==========================================
  // WAHLBERECHTIGUNG PRÜFEN
  // ==========================================

  Future<Map<String, dynamic>> getEligibility() async {
    final token = await _getToken();

    final response = await http.get(
      Uri.parse(
        '$baseUrl/elections/$electionId/eligibility',
      ),
      headers: {
        'Authorization': 'Bearer $token',
      },
    ).timeout(
      const Duration(seconds: 15),
    );

    final data = jsonDecode(response.body);

    if (response.statusCode != 200 ||
        data['success'] != true) {
      throw Exception(
        data['message'] ??
            'Wahlberechtigung konnte nicht geprüft werden.',
      );
    }

    if (data['electionId'] != electionId) {
      throw Exception('Ungültige Wahl-ID.');
    }

    return Map<String, dynamic>.from(data);
  }

  // ==========================================
  // VERSCHLÜSSELTE STIMME SENDEN
  // ==========================================

  Future<Map<String, dynamic>> submitEncryptedVote({
    required int wahlkreisNummer,
    required String bundesland,
    required Map<String, dynamic> firstVote,
    required Map<String, dynamic> secondVote,
  }) async {
    final token = await _getToken();

    final response = await http.post(
      Uri.parse(
        '$baseUrl/elections/$electionId/encrypted-vote',
      ),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'wahlkreis': wahlkreisNummer,
        'bundesland': bundesland,
        'firstVote': firstVote,
        'secondVote': secondVote,
      }),
    ).timeout(
      const Duration(seconds: 120),
    );

    final data = jsonDecode(response.body);

    if (response.statusCode != 200 ||
        data['success'] != true ||
        data['saved'] != true) {
      throw Exception(
        data['message'] ??
            'Stimme konnte nicht gespeichert werden.',
      );
    }

    return Map<String, dynamic>.from(data);
  }
}
