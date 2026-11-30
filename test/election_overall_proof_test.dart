
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/services/election_crypto_service.dart';
import '../lib/services/election_zkp_service.dart';

void main() {
  test('Overall Proof erzeugen', () async {
    final crypto = ElectionCryptoService(
      baseUrl: 'http://127.0.0.1:5000',
    );

    final zkp = ElectionZKPService();

    final publicKey = await crypto.getPublicKey(
      'btw_2025',
    );

    final optionIds = [
      'party_a',
      'party_b',
      'party_c',
      'party_d',
    ];

    final ballot = zkp.encryptBallotWithProof(
      optionIds: optionIds,
      selectedOptionId: 'party_b',
      publicKey: publicKey,
      electionId: 'btw_2025',
      ballotContext: 'second_vote_test',
    );

    expect(ballot['votes'].length, 4);
    expect(ballot['overallProof'], isNotNull);

    for (final vote in ballot['votes']) {
      expect(vote['proof'], isNotNull);
      expect(vote.containsKey('randomness'), isFalse);
    }

    expect(
      () => zkp.encryptBallotWithProof(
        optionIds: optionIds,
        selectedOptionId: 'unknown_party',
        publicKey: publicKey,
        electionId: 'btw_2025',
        ballotContext: 'second_vote_test',
      ),
      throwsArgumentError,
    );

    final testData = {
      'electionId': 'btw_2025',
      'ballotContext': 'second_vote_test',
      'optionIds': optionIds,
      ...ballot,
    };

    File('backend/test_overall_proof.json')
        .writeAsStringSync(jsonEncode(testData));

    print('4 Stimmen erfolgreich verschlüsselt.');
    print('4 Individual Proofs erzeugt.');
    print('Overall Proof erzeugt.');
    print('Geheime Zufallszahlen nicht exportiert.');
    print('Ungültige Partei abgelehnt.');
    print('Testdaten erfolgreich exportiert.');
  });
}
