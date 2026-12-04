class CryptoMath {
  static BigInt modPow(
    BigInt base,
    BigInt exponent,
    BigInt modulus,
  ) {
    return base.modPow(exponent, modulus);
  }
}