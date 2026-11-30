import 'dart:js_interop';

@JS('cryptoModPow')
external JSString _cryptoModPow(
  JSString base,
  JSString exponent,
  JSString modulus,
);

class NativeCryptoMath {
  static BigInt modPow(
    BigInt base,
    BigInt exponent,
    BigInt modulus,
  ) {
    final result = _cryptoModPow(
      base.toString().toJS,
      exponent.toString().toJS,
      modulus.toString().toJS,
    );

    return BigInt.parse(result.toDart);
  }
}