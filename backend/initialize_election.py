import firebase_admin

from firebase_admin import credentials, firestore
from getpass import getpass
from pathlib import Path

from services.election_crypto_service import (
    ElectionCryptoService,
)


# ==================================================
# FIREBASE INITIALISIEREN
# ==================================================

BASE_DIR = Path(__file__).resolve().parent

cred = credentials.Certificate(
    str(BASE_DIR / "serviceAccountKey.json")
)

firebase_admin.initialize_app(cred)

db = firestore.client()

crypto = ElectionCryptoService(db)

ELECTION_ID = "btw_2025"


# ==================================================
# WAHL INITIALISIEREN
# ==================================================

def initialize_election():

    existing_key = crypto.get_public_key(
        ELECTION_ID
    )

    if existing_key is not None:

        print("Die Wahl besitzt bereits einen öffentlichen Schlüssel.")
        return

    private_key_path = (
        BASE_DIR
        / "private_keys"
        / f"{ELECTION_ID}.json"
    )

    if private_key_path.exists():

        print("Eine private Schlüsseldatei existiert bereits.")
        print("Bitte Schlüsselverwaltung überprüfen.")
        return

    password = getpass(
        "Passwort für privaten Wahlschlüssel: "
    )

    if len(password) < 16:

        print("Das Passwort muss mindestens 16 Zeichen haben.")
        return

    confirmation = getpass(
        "Passwort wiederholen: "
    )

    if password != confirmation:

        print("Passwörter stimmen nicht überein.")
        return

    print("Wahlschlüssel werden generiert ...")

    public_key, private_key = (
        crypto.generate_keys()
    )

    # Privaten Schlüssel zuerst speichern

    path = crypto.save_private_key(
        ELECTION_ID,
        private_key,
        password,
    )

    # Gespeicherten Schlüssel überprüfen

    loaded_key = crypto.load_private_key(
        ELECTION_ID,
        password,
    )

    if loaded_key != private_key:
        raise RuntimeError(
            "Überprüfung des privaten Schlüssels fehlgeschlagen."
        )

    # Mathematische Übereinstimmung überprüfen

    if pow(
        int(public_key["g"]),
        int(loaded_key["x"]),
        int(public_key["p"]),
    ) != int(public_key["y"]):

        raise RuntimeError(
            "Schlüsselpaar stimmt nicht überein."
        )

    # Öffentlichen Schlüssel in Firestore speichern

    crypto.save_public_key(
        ELECTION_ID,
        public_key,
    )

    print("Wahl erfolgreich initialisiert!")
    print("Wahl-ID:", ELECTION_ID)
    print("Öffentlicher Schlüssel in Firestore gespeichert.")
    print("Privater Schlüssel verschlüsselt gespeichert.")
    print("Dateipfad:", path)


if __name__ == "__main__":
    initialize_election()