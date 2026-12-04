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
globalThis.downloadTestJson = function (jsonText) {
    const blob = new Blob(
        [jsonText],
        { type: "application/json" }
    );

    const url = URL.createObjectURL(blob);

    const link = document.createElement("a");

    link.href = url;
    link.download = "test_native_ballot.json";

    document.body.appendChild(link);
    link.click();
    link.remove();

    setTimeout(() => URL.revokeObjectURL(url), 1000);
};