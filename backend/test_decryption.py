import json
from pathlib import Path
from getpass import getpass

import firebase_admin
from firebase_admin import credentials, firestore

from services.election_crypto_service import ElectionCryptoService

BASE_DIR = Path(__file__).resolve().parent

cred = credentials.Certificate(
    str(BASE_DIR / "serviceAccountKey.json")
)

firebase_admin.initialize_app(cred)

db = firestore.client()

crypto = ElectionCryptoService(db=db)

with (BASE_DIR / "test_encrypted_votes.json").open(
    "r", encoding="utf-8"
) as file:
    test_data = json.load(file)

election_id = test_data["electionId"]

public_key = crypto.get_public_key(election_id)

if public_key is None:
    raise ValueError("Öffentlicher Schlüssel fehlt.")

password = getpass("Passwort des privaten Wahlschlüssels: ")

private_key = crypto.load_private_key(
    election_id,
    password,
)

for index, vote in enumerate(test_data["votes"], start=1):

    decrypted = crypto.decrypt_test_vote(
        alpha=vote["alpha"],
        beta=vote["beta"],
        public_key=public_key,
        private_key=private_key,
    )

    expected = vote["expected"]

    print(f"Teststimme {index}:")
    print(f"  Erwartet: {expected}")
    print(f"  Entschlüsselt: {decrypted}")

    assert decrypted == expected, "Entschlüsselung fehlgeschlagen!"

    print("  Erfolgreich!")

print("\nAlle Entschlüsselungstests bestanden!")