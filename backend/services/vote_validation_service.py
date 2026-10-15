class VoteValidationService:

    def __init__(
        self,
        wahlkreis_service,
        candidate_service,
        party_list_service,
        supported_election_id,
    ):

        self.wahlkreis_service = (
            wahlkreis_service
        )

        self.candidate_service = (
            candidate_service
        )

        self.party_list_service = (
            party_list_service
        )

        self.supported_election_id = (
            supported_election_id
        )


    def validate_vote(
        self,
        election_id,
        wahlkreis_nummer,
        bundesland,
        first_vote_candidacy_id,
        second_vote_party_id,
    ):

        # ==========================================
        # WAHL PRÜFEN
        # ==========================================

        if (
            election_id
            != self.supported_election_id
        ):

            raise ValueError(
                "Diese Wahl wird momentan "
                "nicht unterstützt."
            )


        # ==========================================
        # WAHLKREIS PRÜFEN
        # ==========================================

        try:
            wahlkreis_nummer = int(
                wahlkreis_nummer
            )

        except (
            TypeError,
            ValueError,
        ):

            raise ValueError(
                "Der Wahlkreis ist ungültig."
            )


        bundesland = str(
            bundesland or ""
        ).strip()

        if not bundesland:

            raise ValueError(
                "Das Bundesland fehlt."
            )


        official_wahlkreis = (
            self.wahlkreis_service
            .get_wahlkreis_by_nummer(
                wahlkreis_nummer
            )
        )

        if official_wahlkreis is None:

            raise ValueError(
                "Der Wahlkreis wurde "
                "nicht gefunden."
            )


        official_bundesland = (
            official_wahlkreis[
                "bundesland"
            ]
        )


        if (
            official_bundesland
            != bundesland
        ):

            raise ValueError(
                "Das übertragene Bundesland "
                "passt nicht zum Wahlkreis."
            )


        # ==========================================
        # ERSTSTIMME PRÜFEN
        # ==========================================

        first_vote_candidacy_id = str(
            first_vote_candidacy_id
            or ""
        ).strip()

        if not first_vote_candidacy_id:

            raise ValueError(
                "Die Erststimme fehlt."
            )


        candidates = (
            self.candidate_service
            .get_candidates(
                wahlkreis_nummer
            )
        )


        selected_candidate = None

        for candidate in candidates:

            candidate_id = str(
                candidate.get(
                    "candidacyId",
                    "",
                )
            )

            if (
                candidate_id
                == first_vote_candidacy_id
            ):

                selected_candidate = (
                    candidate
                )

                break


        if selected_candidate is None:

            raise ValueError(
                "Die gewählte Kandidatur "
                "gehört nicht zu diesem "
                "Wahlkreis."
            )


        # ==========================================
        # ZWEITSTIMME PRÜFEN
        # ==========================================

        second_vote_party_id = str(
            second_vote_party_id
            or ""
        ).strip()

        if not second_vote_party_id:

            raise ValueError(
                "Die Zweitstimme fehlt."
            )


        party_data = (
            self.party_list_service
            .get_party_lists(
                election_id,
                official_bundesland,
            )
        )


        selected_party = None

        for party in party_data[
            "partyLists"
        ]:

            party_id = str(
                party.get(
                    "id",
                    "",
                )
            )

            if (
                party_id
                == second_vote_party_id
            ):

                selected_party = party

                break


        if selected_party is None:

            raise ValueError(
                "Die gewählte Partei besitzt "
                "in diesem Bundesland keine "
                "gültige Landesliste."
            )


        # ==========================================
        # NORMALISIERTES ERGEBNIS
        # ==========================================

        return {
            "valid": True,

            "electionId":
                election_id,

            "wahlkreis": {
                "nummer":
                    official_wahlkreis[
                        "nummer"
                    ],

                "name":
                    official_wahlkreis[
                        "name"
                    ],

                "bundesland":
                    official_bundesland,
            },

            "firstVote": {
                "candidacyId":
                    selected_candidate[
                        "candidacyId"
                    ],

                "name":
                    selected_candidate[
                        "name"
                    ],

                "party":
                    selected_candidate[
                        "party"
                    ],
            },

            "secondVote": {
                "partyId":
                    selected_party[
                        "id"
                    ],

                "shortName":
                    selected_party[
                        "shortName"
                    ],

                "name":
                    selected_party[
                        "name"
                    ],

                "position":
                    selected_party[
                        "position"
                    ],
            },
        }