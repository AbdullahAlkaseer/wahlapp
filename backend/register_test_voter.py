
import firebase_admin

from firebase_admin import credentials, firestore, auth
from pathlib import Path


BASE_DIR = Path(__file__).resolve().parent

cred = credentials.Certificate(
    str(BASE_DIR / "serviceAccountKey.json")
)

firebase_admin.initialize_app(cred)

db = firestore.client()

ELECTION_ID = "btw_2025_test"


def register_test_voter():

    uid = input("Benutzer-UID eingeben: ").strip()

    if not uid:
        raise ValueError("UID fehlt.")

    wahlkreis_nummer = int(
        input("Wahlkreisnummer eingeben: ")
    )

    # Firebase-Authentication-Konto überprüfen.

    auth_user = auth.get_user(uid)

    if auth_user.disabled:
        raise ValueError("Benutzerkonto ist deaktiviert.")

    user_ref = (
        db.collection("users")
        .document(uid)
    )

    election_ref = (
        db.collection("elections")
        .document(ELECTION_ID)
    )

    settings_ref = (
        election_ref.collection("settings")
        .document("encrypted_voting")
    )

    configuration_ref = (
        election_ref
        .collection("ballot_configurations")
        .document(str(wahlkreis_nummer))
    )

    voter_ref = (
        election_ref.collection("voters")
        .document(uid)
    )

    transaction = db.transaction()

    @firestore.transactional
    def register(transaction):

        user_snapshot = user_ref.get(
            transaction=transaction
        )

        settings_snapshot = settings_ref.get(
            transaction=transaction
        )

        configuration_snapshot = configuration_ref.get(
            transaction=transaction
        )

        voter_snapshot = voter_ref.get(
            transaction=transaction
        )

        if not user_snapshot.exists:
            raise ValueError("Benutzer nicht gefunden.")

        user_data = user_snapshot.to_dict() or {}

        if user_data.get("blocked") is True:
            raise ValueError("Benutzerkonto gesperrt.")

        if user_data.get("isVerified") is not True:
            raise ValueError(
                "Identität wurde nicht verifiziert."
            )

        settings = settings_snapshot.to_dict() or {}

        if settings.get("isOpen") is not False:
            raise ValueError("Die Wahl muss geschlossen sein.")

        if settings.get("configurationFrozen") is not True:
            raise ValueError("Wahlkonfiguration nicht fixiert.")

        if not configuration_snapshot.exists:
            raise ValueError("Wahlkreis nicht verfügbar.")

        if voter_snapshot.exists:
            raise ValueError(
                "Benutzer wurde bereits registriert."
            )

        configuration = configuration_snapshot.to_dict()

        transaction.create(
            voter_ref,
            {
                "eligible": True,
                "hasVoted": False,
                "wahlkreisNummer": wahlkreis_nummer,
                "bundesland": configuration["bundesland"],
                "schemaVersion": 2,
            },
        )

    register(transaction)

    print()
    print("Wahlberechtigung erfolgreich eingerichtet!")
    print("Wahl-ID:", ELECTION_ID)
    print("Wahlkreis:", wahlkreis_nummer)
    print("Wahlberechtigt: Ja")
    print("Bereits abgestimmt: Nein")


if __name__ == "__main__":
    register_test_voter()
