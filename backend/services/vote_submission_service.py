from google.cloud import firestore


class AlreadyVotedError(Exception):
    pass


class DocumentAlreadyUsedError(AlreadyVotedError):
    code = "DOCUMENT_ALREADY_USED"


class UserNotAllowedError(Exception):
    pass


class VoteSubmissionService:

    def __init__(
        self,
        db,
        vote_validation_service,
    ):
        self.db = db
        self.vote_validation_service = vote_validation_service


    def submit_vote(
        self,
        uid,
        election_id,
        wahlkreis_nummer,
        bundesland,
        first_vote_candidacy_id,
        second_vote_party_id,
        authorization_check,
        document_hash,
    ):

        if not uid:
            raise UserNotAllowedError(
                "Der Benutzer ist nicht authentifiziert."
            )

        if not document_hash:
            raise UserNotAllowedError(
                "Bitte identifizieren Sie sich erneut."
            )

        authorization_check()

        # Auswahl erneut serverseitig prüfen.
        validated_vote = (
            self.vote_validation_service.validate_vote(
                election_id=election_id,
                wahlkreis_nummer=wahlkreis_nummer,
                bundesland=bundesland,
                first_vote_candidacy_id=
                    first_vote_candidacy_id,
                second_vote_party_id=
                    second_vote_party_id,
            )
        )

        election_ref = (
            self.db
            .collection("elections")
            .document(election_id)
        )

        voter_ref = (
            election_ref
            .collection("voters")
            .document(uid)
        )

        ballot_ref = (
            election_ref
            .collection("ballots")
            .document()
        )

        user_ref = (
            self.db
            .collection("users")
            .document(uid)
        )

        # Nur der Code des Ausweises: ohne UID, Stimme und Zeitstempel.
        used_document_ref = (
            election_ref
            .collection("usedDocuments")
            .document(document_hash)
        )

        wahlkreis = validated_vote["wahlkreis"]
        first_vote = validated_vote["firstVote"]
        second_vote = validated_vote["secondVote"]

        # Wichtig:
        # Im ballot steht keine UID und keine E-Mail.
        ballot_data = {
            "schemaVersion": 1,

            "electionId":
                election_id,

            "wahlkreisNummer":
                wahlkreis["nummer"],

            "wahlkreisName":
                wahlkreis["name"],

            "bundesland":
                wahlkreis["bundesland"],

            "firstVoteCandidacyId":
                first_vote["candidacyId"],

            "firstVoteCandidateName":
                first_vote["name"],

            "firstVotePartyName":
                first_vote["party"],

            "secondVotePartyId":
                second_vote["partyId"],

            "secondVotePartyShortName":
                second_vote["shortName"],

            "secondVotePartyName":
                second_vote["name"],

            "submittedAt":
                firestore.SERVER_TIMESTAMP,
        }

        transaction = self.db.transaction()

        @firestore.transactional
        def save_vote(transaction):

            # Benutzerkonto prüfen.
            user_snapshot = user_ref.get(
                transaction=transaction
            )

            if not user_snapshot.exists:
                raise UserNotAllowedError(
                    "Das Benutzerkonto wurde nicht gefunden."
                )

            user_data = (
                user_snapshot.to_dict()
                or {}
            )

            if user_data.get("blocked") is True:
                raise UserNotAllowedError(
                    "Dieses Benutzerkonto ist gesperrt."
                )

            # Prüfen, ob genau bei dieser Wahl
            # bereits abgestimmt wurde.
            voter_snapshot = voter_ref.get(
                transaction=transaction
            )

            if voter_snapshot.exists:
                voter_data = (
                    voter_snapshot.to_dict()
                    or {}
                )

                if voter_data.get("hasVoted") is True:
                    raise AlreadyVotedError(
                        "Sie haben bei dieser Wahl "
                        "bereits abgestimmt."
                    )

            # Derselbe Ausweis darf auch mit einem zweiten
            # Benutzerkonto nicht noch einmal wählen.
            if used_document_ref.get(
                transaction=transaction
            ).exists:
                raise DocumentAlreadyUsedError(
                    "Dieser Ausweis wurde "
                    "bereits verwendet."
                )

            # Check again in each transaction attempt, immediately before writes.
            authorization_check()

            # Stimme ohne Benutzer-ID speichern.
            transaction.set(
                ballot_ref,
                ballot_data,
            )

            # Ausweis als benutzt markieren.
            transaction.set(
                used_document_ref,
                {"schemaVersion": 1},
            )

            # Benutzer separat als gewählt markieren.
            transaction.set(
                voter_ref,
                {
                    "hasVoted": True,
                    "votedAt":
                        firestore.SERVER_TIMESTAMP,
                    "schemaVersion": 1,
                },
            )

        save_vote(transaction)

        return {
            "saved": True,
            "electionId": election_id,
            "message":
                "Ihre Stimme wurde erfolgreich gespeichert.",
        }