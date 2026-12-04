import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'crypto_math.dart';
import 'election_crypto_service.dart';

class ElectionZKPService {
  final Random _random = Random.secure();

  BigInt _randomNumber(BigInt q) {
    final byteLength = (q.bitLength + 7) ~/ 8;

    BigInt result;

    do {
      result = BigInt.zero;

      for (int i = 0; i < byteLength; i++) {
        result = (result << 8) |
            BigInt.from(_random.nextInt(256));
      }
    } while (result >= q);

    return result;
  }

  BigInt _nonZeroRandom(BigInt q) {
    BigInt result;

    do {
      result = _randomNumber(q);
    } while (result == BigInt.zero);

    return result;
  }

  BigInt _challenge(List<dynamic> values, BigInt q) {
    final encoded = jsonEncode(
      values.map((value) => value.toString()).toList(),
    );

    final digest = sha256.convert(
      utf8.encode(encoded),
    );

    final number = BigInt.parse(
      digest.toString(),
      radix: 16,
    );

    return number % q;
  }

  // Öffentliche Methode für Individual Proof

  Map<String, dynamic> encryptWithProof({
    required int vote,
    required ElectionPublicKey publicKey,
    required String electionId,
    required String ballotContext,
  }) {
    if (!publicKey.isValid()) {
      throw ArgumentError(
        'Ungültiger öffentlicher Schlüssel.',
      );
    }

    return _encryptWithProof(
      vote: vote,
      publicKey: publicKey,
      electionId: electionId,
      ballotContext: ballotContext,
    );
  }

  // Interne Verschlüsselung und Beweiserzeugung

  Map<String, dynamic> _encryptWithProof({
    required int vote,
    required ElectionPublicKey publicKey,
    required String electionId,
    required String ballotContext,
    bool includeRandomness = false,
  }) {
    if (vote != 0 && vote != 1) {
      throw ArgumentError(
        'Eine Stimme muss 0 oder 1 sein.',
      );
    }

    final p = publicKey.p;
    final q = publicKey.q;
    final g = publicKey.g;
    final y = publicKey.y;

    final r = _nonZeroRandom(q);

    final alpha = CryptoMath.modPow(g, r, p);

    final beta = (
      CryptoMath.modPow(y, r, p) *
      CryptoMath.modPow(g, BigInt.from(vote), p)
    ) % p;

    final fakeVote = 1 - vote;

    final a = List<BigInt>.filled(2, BigInt.zero);
    final b = List<BigInt>.filled(2, BigInt.zero);
    final c = List<BigInt>.filled(2, BigInt.zero);
    final s = List<BigInt>.filled(2, BigInt.zero);

    // Simulierter Beweis

    c[fakeVote] = _randomNumber(q);
    s[fakeVote] = _randomNumber(q);

    final adjustedBeta = (
      beta *
      CryptoMath.modPow(
        g,
        BigInt.from(fakeVote),
        p,
      ).modInverse(p)
    ) % p;

    a[fakeVote] = (
      CryptoMath.modPow(g, s[fakeVote], p) *
      CryptoMath.modPow(
        alpha,
        c[fakeVote],
        p,
      ).modInverse(p)
    ) % p;

    b[fakeVote] = (
      CryptoMath.modPow(y, s[fakeVote], p) *
      CryptoMath.modPow(
        adjustedBeta,
        c[fakeVote],
        p,
      ).modInverse(p)
    ) % p;

    // Echter Beweis

    final w = _nonZeroRandom(q);

    a[vote] = CryptoMath.modPow(g, w, p);
    b[vote] = CryptoMath.modPow(y, w, p);

    // Fiat-Shamir-Challenge

    final totalChallenge = _challenge(
      [
        'wahl-app-zkp-individual-v1',
        electionId,
        ballotContext,
        p,
        q,
        g,
        y,
        alpha,
        beta,
        a[0],
        b[0],
        a[1],
        b[1],
      ],
      q,
    );

    c[vote] = (
      totalChallenge - c[fakeVote]
    ) % q;

    s[vote] = (
      w + c[vote] * r
    ) % q;

    final proof = List.generate(
      2,
      (i) => {
        'a': a[i].toString(),
        'b': b[i].toString(),
        'challenge': c[i].toString(),
        'response': s[i].toString(),
      },
    );

    return {
      'alpha': alpha.toString(),
      'beta': beta.toString(),
      'proof': proof,
      if (includeRandomness)
        'randomness': r.toString(),
    };
  }

  // Overall Proof

  Map<String, dynamic> encryptBallotWithProof({
    required List<String> optionIds,
    required String selectedOptionId,
    required ElectionPublicKey publicKey,
    required String electionId,
    required String ballotContext,
  }) {
    if (!publicKey.isValid()) {
      throw ArgumentError(
        'Ungültiger Schlüssel.',
      );
    }

    if (optionIds.isEmpty ||
        optionIds.toSet().length != optionIds.length ||
        BigInt.from(optionIds.length) >= publicKey.q) {
      throw ArgumentError(
        'Ungültige Wahlliste.',
      );
    }

    if (!optionIds.contains(selectedOptionId)) {
      throw ArgumentError(
        'Ungültige Auswahl.',
      );
    }

    final p = publicKey.p;
    final q = publicKey.q;
    final g = publicKey.g;
    final y = publicKey.y;

    BigInt alphaTotal = BigInt.one;
    BigInt betaTotal = BigInt.one;
    BigInt randomnessTotal = BigInt.zero;

    final encryptedVotes = <Map<String, dynamic>>[];

    for (final optionId in optionIds) {
      final vote = optionId == selectedOptionId ? 1 : 0;

      final context = jsonEncode([
        ballotContext,
        optionId,
      ]);

      final encrypted = _encryptWithProof(
        vote: vote,
        publicKey: publicKey,
        electionId: electionId,
        ballotContext: context,
        includeRandomness: true,
      );

      final alpha = BigInt.parse(
        encrypted['alpha'],
      );

      final beta = BigInt.parse(
        encrypted['beta'],
      );

      final r = BigInt.parse(
        encrypted.remove('randomness') as String,
      );

      alphaTotal = (alphaTotal * alpha) % p;

      betaTotal = (betaTotal * beta) % p;

      randomnessTotal = (randomnessTotal + r) % q;

      encryptedVotes.add(encrypted);
    }

    // Overall Proof erzeugen

    final w = _nonZeroRandom(q);

    final a = CryptoMath.modPow(g, w, p);
    final b = CryptoMath.modPow(y, w, p);

    final challenge = _challenge(
      [
        'wahl-app-zkp-overall-v1',
        electionId,
        ballotContext,
        p,
        q,
        g,
        y,
        optionIds.length,
        ...optionIds,
        alphaTotal,
        betaTotal,
        a,
        b,
      ],
      q,
    );

    final response = (
      w + challenge * randomnessTotal
    ) % q;

    return {
      'votes': encryptedVotes,
      'overallProof': {
        'a': a.toString(),
        'b': b.toString(),
        'challenge': challenge.toString(),
        'response': response.toString(),
      },
    };
  }
}