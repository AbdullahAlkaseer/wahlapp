import 'native_crypto_math.dart';

class CryptoMath {
  static const bool useNative = bool.fromEnvironment(
    'USE_NATIVE_CRYPTO',
    defaultValue: false,
  );

  static BigInt modPow(
    BigInt base,
    BigInt exponent,
    BigInt modulus,
  ) {
    if (useNative) {
      return NativeCryptoMath.modPow(
        base,
        exponent,
        modulus,
      );
    }

    return base.modPow(exponent, modulus);
  }
}