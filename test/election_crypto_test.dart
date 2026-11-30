import 'package:flutter_test/flutter_test.dart';
import 'dart:convert';
import 'dart:io';
import '../lib/services/election_crypto_service.dart';

void main() {

  test('ElGamal Verschlüsselung testen', () async {
    final crypto = ElectionCryptoService(
      baseUrl: 'http://127.0.0.1:5000',
    );

    final publicKey = await crypto.getPublicKey(
      'btw_2025',
    );

    expect(publicKey.isValid(), isTrue);

    print('Öffentlicher Schlüssel erfolgreich geladen.');

    final vote0 = crypto.encryptVote(
      vote: 0,
      publicKey: publicKey,
    );

    final vote1 = crypto.encryptVote(
      vote: 1,
      publicKey: publicKey,
    );

    final vote1Again = crypto.encryptVote(
      vote: 1,
      publicKey: publicKey,
    );
    final testData = {
  'electionId': 'btw_2025',
  'votes': [
    {
      'expected': 0,
      ...vote0.toJson(),
    },
    {
      'expected': 1,
      ...vote1.toJson(),
    },
    {
      'expected': 1,
      ...vote1Again.toJson(),
    },
  ],
};

File('backend/test_encrypted_votes.json')
    .writeAsStringSync(jsonEncode(testData));

print('Verschlüsselte Teststimmen exportiert.');

    expect(vote0.alpha > BigInt.zero, isTrue);
    expect(vote0.beta > BigInt.zero, isTrue);

    expect(vote1.alpha > BigInt.zero, isTrue);
    expect(vote1.beta > BigInt.zero, isTrue);

    expect(vote1.alpha, isNot(vote1Again.alpha));

    expect(
      () => crypto.encryptVote(
        vote: 2,
        publicKey: publicKey,
      ),
      throwsArgumentError,
    );

    print('Stimme 0 erfolgreich verschlüsselt.');
    print('Stimme 1 erfolgreich verschlüsselt.');
    print('Zufällige Verschlüsselung funktioniert.');
    print('Ungültige Stimme wurde abgelehnt.');
  });
}