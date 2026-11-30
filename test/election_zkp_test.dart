
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/services/election_crypto_service.dart';
import '../lib/services/election_zkp_service.dart';

void main() {
  test('Zero-Knowledge Proofs erzeugen', () async {
    final crypto = ElectionCryptoService(
      baseUrl: 'http://127.0.0.1:5000',
    );

    final zkp = ElectionZKPService();

    final publicKey = await crypto.getPublicKey('btw_2025');

    final vote0 = zkp.encryptWithProof(
      vote: 0,
      publicKey: publicKey,
      electionId: 'btw_2025',
      ballotContext: 'test_party_a',
    );

    final vote1 = zkp.encryptWithProof(
      vote: 1,
      publicKey: publicKey,
      electionId: 'btw_2025',
      ballotContext: 'test_party_b',
    );

    expect(vote0['proof'], isNotNull);
    expect(vote1['proof'], isNotNull);

    expect(
      () => zkp.encryptWithProof(
        vote: 5,
        publicKey: publicKey,
        electionId: 'btw_2025',
        ballotContext: 'test_party_c',
      ),
      throwsArgumentError,
    );

    final testData = {
      'electionId': 'btw_2025',
      'votes': [
        {
          'ballotContext': 'test_party_a',
          ...vote0,
        },
        {
          'ballotContext': 'test_party_b',
          ...vote1,
        },
      ],
    };

    File('backend/test_zkp_votes.json')
        .writeAsStringSync(jsonEncode(testData));

    print('ZKP für Stimme 0 erfolgreich erzeugt.');
    print('ZKP für Stimme 1 erfolgreich erzeugt.');
    print('Ungültige Stimme 5 abgelehnt.');
    print('Testdaten erfolgreich exportiert.');
  });
}
