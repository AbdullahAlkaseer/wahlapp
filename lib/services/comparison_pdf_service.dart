import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ComparisonPdfException implements Exception {
  const ComparisonPdfException(this.message);
  final String message;
  @override
  String toString() => message;
}

Uri comparisonPdfUri(String url, {bool viaBackend = kIsWeb}) {
  if (!viaBackend) return Uri.parse(url);
  const base = String.fromEnvironment(
    'PDF_BACKEND_URL',
    defaultValue: 'http://127.0.0.1:5000',
  );
  final backend = Uri.parse(base);
  if (kIsWeb && Uri.base.scheme == 'https' && backend.scheme != 'https') {
    throw const ComparisonPdfException(
      'Die HTTPS-App benötigt ein HTTPS-Backend. PDF_BACKEND_URL ist noch auf HTTP eingestellt.',
    );
  }
  return backend.replace(
    path: '${backend.path.replaceFirst(RegExp(r'/$'), '')}/comparison/pdf',
    queryParameters: {'url': url},
    fragment: '',
  );
}

Future<Uint8List> loadComparisonPdf(
  String url, {
  http.Client? client,
  bool viaBackend = kIsWeb,
}) async {
  final connection = client ?? http.Client();
  try {
    return await _download(
      connection,
      comparisonPdfUri(url, viaBackend: viaBackend),
    ).timeout(const Duration(seconds: 45));
  } on ComparisonPdfException {
    rethrow;
  } on TimeoutException {
    throw const ComparisonPdfException(
      'Zeitüberschreitung beim Laden des PDFs.',
    );
  } on http.ClientException catch (error) {
    throw ComparisonPdfException(
      'PDF-Verbindung fehlgeschlagen. Prüfe, ob das Flask-Backend erreichbar ist. '
      'Browser können HTTP, CORS oder fehlende Verbindungen blockieren. Details: ${error.message}',
    );
  } finally {
    if (client == null) connection.close();
  }
}

Future<Uint8List> _download(http.Client client, Uri uri) async {
  final response = await client.send(http.Request('GET', uri));
  if (response.statusCode != 200) {
    String? message;
    if (response.headers['content-type']?.contains('application/json') ==
        true) {
      final text = await response.stream.bytesToString();
      try {
        final data = jsonDecode(text);
        if (data is Map && data['message'] is String) {
          message = data['message'] as String;
        }
      } on FormatException {
        // Keep the HTTP status if a server returns malformed JSON.
      }
    }
    throw ComparisonPdfException(
      'PDF konnte nicht geladen werden (HTTP ${response.statusCode}). '
      '${message ?? 'Der Server liefert kein verfügbares PDF.'}',
    );
  }
  final type = response.headers['content-type']
      ?.split(';')
      .first
      .trim()
      .toLowerCase();
  if (type != 'application/pdf' && type != 'application/octet-stream') {
    throw const ComparisonPdfException(
      'Die Quelle liefert kein PDF. Möglicherweise handelt es sich um eine Webseite.',
    );
  }
  const limit = 25 * 1024 * 1024;
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream) {
    if (bytes.length + chunk.length > limit) {
      throw const ComparisonPdfException(
        'Das PDF überschreitet die erlaubten 25 MB.',
      );
    }
    bytes.add(chunk);
  }
  final payload = bytes.takeBytes();
  if (payload.length < 5 ||
      ascii.decode(payload.sublist(0, 5), allowInvalid: true) != '%PDF-') {
    throw const ComparisonPdfException(
      'Die Quelle enthält keine gültige PDF-Datei.',
    );
  }
  return payload;
}
