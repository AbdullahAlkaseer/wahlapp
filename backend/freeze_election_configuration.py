
from app import (
    db,
    wahlkreis_service,
    candidate_service,
    party_list_service,
)

from google.cloud import firestore


ELECTION_ID = "btw_2025_test"
SOURCE_ELECTION_ID = "btw_2025"


def get_option_ids(items, field):

    option_ids = []

    for item in items:

        value = item.get(field)

        if value is None or not str(value).strip():
            raise ValueError("Ungültige Wahloption.")

        option_ids.append(str(value))

    if not option_ids:
        raise ValueError("Die Wahlliste ist leer.")

    if len(option_ids) != len(set(option_ids)):
        raise ValueError("Doppelte Wahloptionen.")

    return sorted(option_ids)


def freeze_configuration():

    election_ref = (
        db.collection("elections")
        .document(ELECTION_ID)
    )

    settings_ref = (
        election_ref.collection("settings")
        .document("encrypted_voting")
    )

    settings = settings_ref.get().to_dict() or {}

    if not settings:
        raise RuntimeError("Testwahl nicht initialisiert.")

    if settings.get("isOpen") is not False:
        raise RuntimeError("Die Wahl muss geschlossen sein.")

    if settings.get("configurationFrozen") is True:
        raise RuntimeError(
            "Die Wahlkonfiguration ist bereits eingefroren."
        )

    wahlkreis_nummer = int(
        input("Wahlkreisnummer eingeben: ")
    )

    wahlkreis = (
        wahlkreis_service
        .get_wahlkreis_by_nummer(wahlkreis_nummer)
    )

    if wahlkreis is None:
        raise ValueError("Wahlkreis nicht gefunden.")

    bundesland = wahlkreis["bundesland"]

    candidates = candidate_service.get_candidates(
        wahlkreis_nummer
    )

    party_data = party_list_service.get_party_lists(
        SOURCE_ELECTION_ID,
        bundesland,
    )

    first_vote_ids = get_option_ids(
        candidates,
        "candidacyId",
    )

    second_vote_ids = get_option_ids(
        party_data["partyLists"],
        "id",
    )

    configuration = {
        "schemaVersion": 1,
        "electionId": ELECTION_ID,
        "sourceElectionId": SOURCE_ELECTION_ID,
        "wahlkreis": wahlkreis_nummer,
        "wahlkreisName": wahlkreis["name"],
        "bundesland": bundesland,

        "firstVote": {
            "optionIds": first_vote_ids,
            "ballotContext":
                f"first_vote:{wahlkreis_nummer}",
        },

        "secondVote": {
            "optionIds": second_vote_ids,
            "ballotContext":
                f"second_vote:{wahlkreis_nummer}",
        },
    }

    configuration_ref = (
        election_ref
        .collection("ballot_configurations")
        .document(str(wahlkreis_nummer))
    )

    transaction = db.transaction()

    @firestore.transactional
    def save_configuration(transaction):

        snapshot = settings_ref.get(
            transaction=transaction
        )

        current = snapshot.to_dict() or {}

        if current.get("isOpen") is not False:
            raise RuntimeError("Die Wahl ist nicht geschlossen.")

        if current.get("configurationFrozen") is not False:
            raise RuntimeError("Konfiguration bereits fixiert.")

        transaction.create(
            configuration_ref,
            configuration,
        )

        transaction.update(
            settings_ref,
            {
                "configurationFrozen": True,
                "frozenAt": firestore.SERVER_TIMESTAMP,
            },
        )

    save_configuration(transaction)

    print()
    print("Wahlkonfiguration erfolgreich eingefroren!")
    print("Wahl-ID:", ELECTION_ID)
    print("Wahlkreis:", wahlkreis_nummer)
    print("Wahlkreisname:", wahlkreis["name"])
    print("Bundesland:", bundesland)
    print("Anzahl Kandidaten:", len(first_vote_ids))
    print("Anzahl Parteien:", len(second_vote_ids))
    print("Die Testwahl bleibt geschlossen.")


if __name__ == "__main__":
    freeze_configuration()
