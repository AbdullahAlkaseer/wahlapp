function cryptoModPow(baseStr, exponentStr, modulusStr) {
    let base = BigInt(baseStr);
    let exponent = BigInt(exponentStr);
    const modulus = BigInt(modulusStr);

    if (modulus <= 0n || exponent < 0n) {
        throw new Error("Ungültige Parameter");
    }

    let result = 1n % modulus;

    base = ((base % modulus) + modulus) % modulus;

    while (exponent > 0n) {
        if (exponent % 2n === 1n) {
            result = (result * base) % modulus;
        }

        exponent = exponent >> 1n;
        base = (base * base) % modulus;
    }

    return result.toString();
}

globalThis.cryptoModPow = cryptoModPow;