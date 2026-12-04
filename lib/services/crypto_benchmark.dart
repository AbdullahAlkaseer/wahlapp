import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'test_json_export.dart';
import 'election_crypto_service.dart';
import 'election_zkp_service.dart';

class CryptoBenchmark {
  static Future<void> run() async {
    debugPrint('===== OPTIMIERTER ZKP TEST =====');

    const electionId = 'btw_2025_test';

    const useNative = bool.fromEnvironment(
      'USE_NATIVE_CRYPTO',
      defaultValue: false,
    );

    debugPrint('Native BigInt aktiviert: $useNative');

    final key = await ElectionCryptoService()
        .getPublicKey(electionId);

    final zkp = ElectionZKPService();

    final firstOptions = List.generate(
      9,
      (i) => 'candidate_$i',
    );

    final secondOptions = List.generate(
      18,
      (i) => 'party_$i',
    );

    final timer = Stopwatch()..start();

    final firstVote = zkp.encryptBallotWithProof(
      optionIds: firstOptions,
      selectedOptionId: firstOptions[0],
      publicKey: key,
      electionId: electionId,
      ballotContext: 'benchmark_first_vote',
    );

    final secondVote = zkp.encryptBallotWithProof(
      optionIds: secondOptions,
      selectedOptionId: secondOptions[0],
      publicKey: key,
      electionId: electionId,
      ballotContext: 'benchmark_second_vote',
    );

    timer.stop();

    debugPrint(
      'Gesamtdauer: ${timer.elapsedMilliseconds} ms',
    );

    final export = {
      'electionId': electionId,
      'publicKey': {
        'p': key.p.toString(),
        'q': key.q.toString(),
        'g': key.g.toString(),
        'y': key.y.toString(),
      },
      'firstVote': {
        'optionIds': firstOptions,
        'ballotContext': 'benchmark_first_vote',
        'ballot': firstVote,
      },
      'secondVote': {
        'optionIds': secondOptions,
        'ballotContext': 'benchmark_second_vote',
        'ballot': secondVote,
      },
    };

    downloadTestJson(jsonEncode(export));

    debugPrint(
      'JSON-Datei erfolgreich zum Download übergeben.',
    );

    debugPrint('===== ZKP TEST ENDE =====');
  }
}