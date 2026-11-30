
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;

class ElectionPublicKey {
  final BigInt p;
  final BigInt q;
  final BigInt g;
  final BigInt y;

  ElectionPublicKey({
    required this.p,
    required this.q,
    required this.g,
    required this.y,
  });

  factory ElectionPublicKey.fromJson(
    Map<String, dynamic> json,
  ) {
    return ElectionPublicKey(
      p: BigInt.parse(json['p']),
      q: BigInt.parse(json['q']),
      g: BigInt.parse(json['g']),
      y: BigInt.parse(json['y']),
    );
  }

  bool isValid() {
    final one = BigInt.one;
    final two = BigInt.from(2);

    if (p.bitLength != 2048) return false;

    if (q <= one) return false;

    if (p != two * q + one) return false;

    if (g <= one || g >= p - one) return false;

    if (y <= one || y >= p - one) return false;

    if (g.modPow(q, p) != one) return false;

    if (y.modPow(q, p) != one) return false;

    return true;
  }
}

// Verschlüsselte Stimme
class EncryptedVote {
  final BigInt alpha;
  final BigInt beta;

  EncryptedVote({
    required this.alpha,
    required this.beta,
  });

  Map<String, dynamic> toJson() {
    return {
      'alpha': alpha.toString(),
      'beta': beta.toString(),
    };
  }
}

class ElectionCryptoService {
  final String baseUrl;

  ElectionCryptoService({
    this.baseUrl = 'http://127.0.0.1:5000',
  });

  // Öffentlichen Schlüssel laden
  Future<ElectionPublicKey> getPublicKey(
    String electionId,
  ) async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/elections/$electionId/public-key',
      ),
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception(
        'Öffentlicher Wahlschlüssel konnte nicht geladen werden.',
      );
    }

    final data = jsonDecode(response.body);

    if (data['success'] != true ||
        data['electionId'] != electionId) {
      throw Exception('Ungültige API-Antwort.');
    }

    final key = ElectionPublicKey.fromJson(
      data['publicKey'],
    );

    if (!key.isValid()) {
      throw Exception(
        'Ungültiger öffentlicher Wahlschlüssel.',
      );
    }

    return key;
  }

  // Sichere Zufallszahl erzeugen
  BigInt _generateRandomNumber(BigInt q) {
    final random = Random.secure();
    final byteLength = (q.bitLength + 7) ~/ 8;

    BigInt result;

    do {
      result = BigInt.zero;

      for (int i = 0; i < byteLength; i++) {
        result = (result << 8) |
            BigInt.from(random.nextInt(256));
      }
    } while (result <= BigInt.zero || result >= q);

    return result;
  }

  // ElGamal-Verschlüsselung
  EncryptedVote encryptVote({
    required int vote,
    required ElectionPublicKey publicKey,
  }) {
    if (vote != 0 && vote != 1) {
      throw ArgumentError(
        'Eine Stimme muss 0 oder 1 sein.',
      );
    }

    if (!publicKey.isValid()) {
      throw ArgumentError(
        'Ungültiger öffentlicher Schlüssel.',
      );
    }

    final p = publicKey.p;
    final q = publicKey.q;
    final g = publicKey.g;
    final y = publicKey.y;

    final r = _generateRandomNumber(q);

    final alpha = g.modPow(r, p);

    final beta = (
      y.modPow(r, p) *
      g.modPow(BigInt.from(vote), p)
    ) % p;

    return EncryptedVote(
      alpha: alpha,
      beta: beta,
    );
  }
}
