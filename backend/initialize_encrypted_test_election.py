
import firebase_admin

from firebase_admin import credentials, firestore
from getpass import getpass
from pathlib import Path

from services.election_crypto_service import (
    ElectionCryptoService,
)


BASE_DIR = Path(__file__).resolve().parent

cred = credentials.Certificate(
    str(BASE_DIR / "serviceAccountKey.json")
)

firebase_admin.initialize_app(cred)

db = firestore.client()

crypto = ElectionCryptoService(db)

ELECTION_ID = "btw_2025_test"


def initialize_test_election():

    election_ref = (
        db.collection("elections")
        .document(ELECTION_ID)
    )

    settings_ref = (
        election_ref.collection("settings")
        .document("encrypted_voting")
    )

    # Vorhandene Testwahl nicht überschreiben.

    if election_ref.get().exists:
        print("Die Testwahl existiert bereits.")
        return

    if settings_ref.get().exists:
        print("Die Wahlkonfiguration existiert bereits.")
        return

    if crypto.get_public_key(ELECTION_ID) is not None:
        print("Ein öffentlicher Schlüssel existiert bereits.")
        return

    private_key_path = (
        BASE_DIR
        / "private_keys"
        / f"{ELECTION_ID}.json"
    )

    if private_key_path.exists():
        print("Ein privater Schlüssel existiert bereits.")
        return

    # Passwort festlegen.

    password = getpass(
        "Passwort für privaten Testwahlschlüssel: "
    )

    if len(password) < 16:
        print("Mindestens 16 Zeichen erforderlich.")
        return

    confirmation = getpass(
        "Passwort wiederholen: "
    )

    if password != confirmation:
        print("Passwörter stimmen nicht überein.")
        return

    print("Testwahlschlüssel werden generiert ...")

    public_key, private_key = crypto.generate_keys()

    # Privaten Schlüssel verschlüsselt speichern.

    path = crypto.save_private_key(
        ELECTION_ID,
        private_key,
        password,
    )

    loaded_key = crypto.load_private_key(
        ELECTION_ID,
        password,
    )

    if loaded_key != private_key:
        raise RuntimeError(
            "Privater Schlüssel konnte nicht überprüft werden."
        )

    if pow(
        int(public_key["g"]),
        int(loaded_key["x"]),
        int(public_key["p"]),
    ) != int(public_key["y"]):

        raise RuntimeError(
            "Schlüsselpaar stimmt nicht überein."
        )

    # Öffentlichen Schlüssel speichern.

    crypto.save_public_key(
        ELECTION_ID,
        public_key,
    )

    # Testwahl und Einstellungen gemeinsam erstellen.

    batch = db.batch()

    batch.create(
        election_ref,
        {
            "name": "Verschlüsselte Bundestags-Testwahl",
            "electionId": ELECTION_ID,
            "sourceElectionId": "btw_2025",
            "isTestElection": True,
            "schemaVersion": 2,
            "createdAt": firestore.SERVER_TIMESTAMP,
        },
    )

    batch.create(
        settings_ref,
        {
            "isOpen": False,
            "configurationFrozen": False,
            "resultsPublished": False,
            "algorithm": "ElGamal",
            "keySize": 2048,
            "individualProofRequired": True,
            "overallProofRequired": True,
            "schemaVersion": 2,
        },
    )

    batch.commit()

    print()
    print("Testwahl erfolgreich initialisiert!")
    print("Wahl-ID:", ELECTION_ID)
    print("Öffentlicher Schlüssel gespeichert.")
    print("Privater Schlüssel verschlüsselt gespeichert.")
    print("Wahlkonfiguration erstellt.")
    print("Die Testwahl ist geschlossen.")
    print("Dateipfad:", path)


if __name__ == "__main__":
    initialize_test_election()
