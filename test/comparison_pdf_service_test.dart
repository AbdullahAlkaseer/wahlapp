import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wahl_app/services/comparison_pdf_service.dart';

const source = 'https://www.spd.de/original.pdf';

void main() {
  test('web requests only the backend and preserves original URL', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/comparison/pdf');
      expect(request.url.queryParameters['url'], source);
      return http.Response(
        '%PDF-1.7\\nfixture',
        200,
        headers: {'content-type': 'application/pdf'},
      );
    });
    final bytes = await loadComparisonPdf(
      source,
      client: client,
      viaBackend: true,
    );
    expect(bytes.take(5), '%PDF-'.codeUnits);
  });

  test('native requests the exact original URL', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), source);
      return http.Response(
        '%PDF-1.7',
        200,
        headers: {'content-type': 'application/pdf'},
      );
    });
    await loadComparisonPdf(source, client: client, viaBackend: false);
  });

  test('upstream HTTP error is retained', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"message":"Die Originalquelle antwortet mit HTTP 403."}',
        502,
        headers: {'content-type': 'application/json'},
      ),
    );
    await expectLater(
      loadComparisonPdf(source, client: client, viaBackend: true),
      throwsA(
        isA<ComparisonPdfException>().having(
          (e) => e.message,
          'message',
          contains('HTTP 403'),
        ),
      ),
    );
  });

  test('HTML and fake PDFs are rejected', () async {
    for (final type in ['text/html', 'application/pdf']) {
      final client = MockClient(
        (_) async => http.Response(
          '<html>not a PDF</html>',
          200,
          headers: {'content-type': type},
        ),
      );
      await expectLater(
        loadComparisonPdf(source, client: client),
        throwsA(isA<ComparisonPdfException>()),
      );
    }
  });

  test('connection errors retain the actual diagnostic', () async {
    final client = MockClient(
      (_) async => throw http.ClientException('Failed to fetch'),
    );
    await expectLater(
      loadComparisonPdf(source, client: client),
      throwsA(
        isA<ComparisonPdfException>().having(
          (e) => e.message,
          'message',
          contains('Failed to fetch'),
        ),
      ),
    );
  });

  test('oversized PDF stream is rejected', () async {
    final client = MockClient(
      (_) async => http.Response.bytes(
        List<int>.filled(25 * 1024 * 1024 + 1, 0),
        200,
        headers: {'content-type': 'application/pdf'},
      ),
    );
    await expectLater(
      loadComparisonPdf(source, client: client),
      throwsA(
        isA<ComparisonPdfException>().having(
          (e) => e.message,
          'message',
          contains('25 MB'),
        ),
      ),
    );
  });
}
