from services.election_crypto_service import ElectionCryptoService


crypto_service = ElectionCryptoService()

public_key, private_key = crypto_service.generate_keys()

print("Schlüssel erfolgreich generiert!")
print("Öffentlicher Schlüssel vorhanden:", bool(public_key))
print("Privater Schlüssel vorhanden:", bool(private_key))
print("Schlüssellänge:", int(public_key["p"]).bit_length())