from services.election_zkp_service import ElectionZKPService

from google.cloud import firestore

from services.vote_submission_service import (
    AlreadyVotedError,
    UserNotAllowedError,
)
class EncryptedVoteSubmissionService:

    def __init__(
        self,
        db,
        vote_validation_service,
        election_crypto_service,
    ):
        self.db = db

        self.vote_validation_service = (
            vote_validation_service
        )

        self.election_crypto_service = (
            election_crypto_service
        )

        self.zkp_service = ElectionZKPService()


    # ==========================================
    # WAHLKONFIGURATION LADEN
    # ==========================================

    
    def get_ballot_configuration(
        self,
        election_id,
        wahlkreis_nummer,
        bundesland,
    ):

        if election_id != "btw_2025_test":
            raise ValueError("Unbekannte verschlüsselte Testwahl.")

        if type(wahlkreis_nummer) is not int:
            raise ValueError("Ungültiger Wahlkreis.")

        election_ref = (
            self.db.collection("elections")
            .document(election_id)
        )

        settings_ref = (
            election_ref.collection("settings")
            .document("encrypted_voting")
        )

        settings = settings_ref.get().to_dict() or {}

        if settings.get("configurationFrozen") is not True:
            raise ValueError(
                "Die Wahlkonfiguration wurde nicht fixiert."
            )

        configuration_ref = (
            election_ref
            .collection("ballot_configurations")
            .document(str(wahlkreis_nummer))
        )

        snapshot = configuration_ref.get()

        if not snapshot.exists:
            raise ValueError(
                "Keine Wahlkonfiguration für diesen Wahlkreis."
            )

        configuration = snapshot.to_dict()

        if configuration.get("electionId") != election_id:
            raise ValueError("Ungültige Wahl-ID.")

        if configuration.get("wahlkreis") != wahlkreis_nummer:
            raise ValueError("Ungültige Wahlkreisnummer.")

        if configuration.get("bundesland") != bundesland:
            raise ValueError(
                "Bundesland passt nicht zum Wahlkreis."
            )

        for vote_type in ("firstVote", "secondVote"):

            vote_config = configuration.get(vote_type)

            if not isinstance(vote_config, dict):
                raise ValueError("Ungültige Wahlkonfiguration.")

            option_ids = vote_config.get("optionIds")

            if not isinstance(option_ids, list) or not option_ids:
                raise ValueError("Ungültige Wahlliste.")

            if any(
                not isinstance(option_id, str)
                or not option_id.strip()
                for option_id in option_ids
            ):
                raise ValueError("Ungültige Wahloption.")

            if len(option_ids) != len(set(option_ids)):
                raise ValueError("Doppelte Wahloptionen.")

            if option_ids != sorted(option_ids):
                raise ValueError("Ungültige Reihenfolge.")

            expected_context = (
                f"first_vote:{wahlkreis_nummer}"
                if vote_type == "firstVote"
                else f"second_vote:{wahlkreis_nummer}"
            )

            if vote_config.get("ballotContext") != expected_context:
                raise ValueError("Ungültiger Wahlkontext.")

        return configuration

    # ==========================================
    # VERSCHLÜSSELTE STIMMEN PRÜFEN
    # ==========================================

    def verify_encrypted_ballot(
        self,
        election_id,
        wahlkreis_nummer,
        bundesland,
        first_vote,
        second_vote,
    ):

        configuration = self.get_ballot_configuration(
            election_id=election_id,
            wahlkreis_nummer=wahlkreis_nummer,
            bundesland=bundesland,
        )

        public_key = (
            self.election_crypto_service
            .get_public_key(election_id)
        )

        if public_key is None:
            raise ValueError(
                "Öffentlicher Schlüssel fehlt."
            )

        for vote, config in (
            (first_vote, configuration["firstVote"]),
            (second_vote, configuration["secondVote"]),
        ):

            if not isinstance(vote, dict):
                raise ValueError("Ungültiger Stimmzettel.")

            if set(vote.keys()) != {
                "votes",
                "overallProof",
            }:
                raise ValueError(
                    "Ungültige Stimmzettelstruktur."
                )

            if not isinstance(vote["votes"], list):
                raise ValueError("Ungültige Stimmenliste.")

            if len(vote["votes"]) != len(config["optionIds"]):
                raise ValueError("Falsche Anzahl an Wahloptionen.")

            for encrypted_vote in vote["votes"]:

                if not isinstance(encrypted_vote, dict):
                    raise ValueError("Ungültige Einzelstimme.")

                if set(encrypted_vote.keys()) != {
                    "alpha",
                    "beta",
                    "proof",
                }:
                    raise ValueError(
                        "Ungültige Einzelstimmenstruktur."
                    )

            valid = self.zkp_service.verify_overall_proof(
                votes=vote["votes"],
                proof=vote["overallProof"],
                public_key=public_key,
                election_id=election_id,
                ballot_context=config["ballotContext"],
                option_ids=config["optionIds"],
            )

            if not valid:
                raise ValueError(
                    "Kryptografischer Beweis ungültig."
                )

        return True


    # ==========================================
    # VERSCHLÜSSELTE STIMME SPEICHERN
    # ==========================================

    def submit_encrypted_vote(
        self,
        uid,
        election_id,
        wahlkreis_nummer,
        bundesland,
        first_vote,
        second_vote,
    ):

        if not uid:
            raise UserNotAllowedError(
                "Benutzer nicht authentifiziert."
            )

        election_ref = (
            self.db.collection("elections")
            .document(election_id)
        )

        settings_ref = (
            election_ref.collection("settings")
            .document("encrypted_voting")
        )

        user_ref = (
            self.db.collection("users")
            .document(uid)
        )

        voter_ref = (
            election_ref.collection("voters")
            .document(uid)
        )

        ballot_ref = (
            election_ref.collection("encrypted_ballots")
            .document()
        )

        # Wahl muss ausdrücklich geöffnet sein.

        settings = settings_ref.get().to_dict() or {}

        if settings.get("isOpen") is not True:
            raise UserNotAllowedError(
                "Die verschlüsselte Wahl ist geschlossen."
            )

        # Kryptografische Beweise überprüfen.

        self.verify_encrypted_ballot(
            election_id=election_id,
            wahlkreis_nummer=wahlkreis_nummer,
            bundesland=bundesland,
            first_vote=first_vote,
            second_vote=second_vote,
        )

        # Verschlüsselter Stimmzettel ohne UID.

        ballot_data = {
            "schemaVersion": 2,
            "electionId": election_id,
            "wahlkreisNummer": wahlkreis_nummer,
            "bundesland": bundesland,
            "algorithm": "ElGamal",
            "firstVote": first_vote,
            "secondVote": second_vote,
        }

        transaction = self.db.transaction()

        @firestore.transactional
        def save_vote(transaction):

            settings_snapshot = settings_ref.get(
                transaction=transaction
            )

            user_snapshot = user_ref.get(
                transaction=transaction
            )

            voter_snapshot = voter_ref.get(
                transaction=transaction
            )

            current_settings = (
                settings_snapshot.to_dict() or {}
            )

            if current_settings.get("isOpen") is not True:
                raise UserNotAllowedError(
                    "Die Wahl ist geschlossen."
                )

            if not user_snapshot.exists:
                raise UserNotAllowedError(
                    "Benutzerkonto nicht gefunden."
                )

            user_data = user_snapshot.to_dict() or {}

            if user_data.get("blocked") is True:
                raise UserNotAllowedError(
                    "Benutzerkonto gesperrt."
                )

            if user_data.get("isVerified") is not True:
                raise UserNotAllowedError(
                    "Identität wurde nicht verifiziert."
                )

            voter_data = voter_snapshot.to_dict() or {}

            if voter_data.get("hasVoted") is True:
                raise AlreadyVotedError(
                    "Sie haben bereits abgestimmt."
                )

            # Wahlberechtigung für diesen Wahlkreis.

            if voter_data.get("eligible") is not True:
                raise UserNotAllowedError(
                    "Keine Wahlberechtigung vorhanden."
                )

            if voter_data.get("wahlkreisNummer") != wahlkreis_nummer:
                raise UserNotAllowedError(
                    "Keine Berechtigung für diesen Wahlkreis."
                )

            # Verschlüsselten Stimmzettel speichern.

            transaction.create(
                ballot_ref,
                ballot_data,
            )

            # Benutzer separat als gewählt markieren.

            transaction.set(
                voter_ref,
                {
                    "hasVoted": True,
                    "schemaVersion": 2,
                },
                merge=True,
            )

        save_vote(transaction)

        return {
            "saved": True,
            "electionId": election_id,
            "message":
                "Ihre verschlüsselte Stimme wurde "
                "erfolgreich gespeichert.",
        }
