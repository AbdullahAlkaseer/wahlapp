import 'dart:math';
import 'package:flutter/foundation.dart';

import 'election_crypto_service.dart';
import 'native_crypto_math.dart';

class CryptoBenchmark {
  static Future<void> run() async {
    debugPrint('===== NATIVE BIGINT TEST START =====');

    final key = await ElectionCryptoService()
        .getPublicKey('btw_2025_test');

    final p = key.p;
    final q = key.q;
    final g = key.g;
    final y = key.y;

    final random = Random.secure();
    const iterations = 10;

    BigInt randomNumber() {
      final byteLength = (q.bitLength + 7) ~/ 8;
      BigInt result;

      do {
        result = BigInt.zero;

        for (int i = 0; i < byteLength; i++) {
          result = (result << 8) |
              BigInt.from(random.nextInt(256));
        }
      } while (result >= q || result == BigInt.zero);

      return result;
    }

    final numbers = List.generate(
      iterations,
      (_) => randomNumber(),
    );

    final bases = List.generate(
      iterations,
      (i) => i.isEven ? g : y,
    );

    // Test 1: Dart BigInt
    debugPrint('Dart BigInt wird getestet ...');

    final dartTimer = Stopwatch()..start();

    final dartResults = List.generate(
      iterations,
      (i) => bases[i].modPow(numbers[i], p),
    );

    dartTimer.stop();

    debugPrint(
      'Dart BigInt: ${dartTimer.elapsedMilliseconds} ms',
    );

    // Test 2: Native JavaScript BigInt
    debugPrint('Native JavaScript BigInt wird getestet ...');

    final nativeTimer = Stopwatch()..start();

    final nativeResults = List.generate(
      iterations,
      (i) => NativeCryptoMath.modPow(
        bases[i],
        numbers[i],
        p,
      ),
    );

    nativeTimer.stop();

    debugPrint(
      'Native BigInt: ${nativeTimer.elapsedMilliseconds} ms',
    );

    // Test 3: Ergebnisse vergleichen
    bool correct = true;

    for (int i = 0; i < iterations; i++) {
      if (dartResults[i] != nativeResults[i]) {
        correct = false;
        break;
      }
    }

    debugPrint(
      'Korrektheit: ${correct ? "BESTANDEN" : "FEHLER"}',
    );

    // Beschleunigung berechnen
    if (nativeTimer.elapsedMicroseconds > 0) {
      final speedup = dartTimer.elapsedMicroseconds /
          nativeTimer.elapsedMicroseconds;

      debugPrint(
        'Beschleunigung: ${speedup.toStringAsFixed(2)}x',
      );
    }

    debugPrint('===== NATIVE BIGINT TEST ENDE =====');
  }
}