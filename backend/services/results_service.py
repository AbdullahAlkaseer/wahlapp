class ResultsService:

    def __init__(self, db):
        self.db = db


    def _percentage(
        self,
        votes,
        total,
    ):
        if total <= 0:
            return 0.0

        return round(
            (votes / total) * 100,
            1,
        )


    def get_results(
        self,
        election_id,
    ):

        ballots_ref = (
            self.db
            .collection("elections")
            .document(election_id)
            .collection("ballots")
        )

        ballot_documents = list(
            ballots_ref.stream()
        )

        total_ballots = len(
            ballot_documents
        )


        # ==================================================
        # ZÄHLER
        # ==================================================

        first_votes = {}
        second_votes = {}

        constituencies = {}
        states = {}

        first_vote_total = 0
        second_vote_total = 0


        # ==================================================
        # STIMMZETTEL AUSWERTEN
        # ==================================================

        for document in ballot_documents:

            ballot = (
                document.to_dict()
                or {}
            )


            # ----------------------------------------------
            # ERSTSTIMME
            # ----------------------------------------------

            candidacy_id = ballot.get(
                "firstVoteCandidacyId"
            )

            candidate_name = ballot.get(
                "firstVoteCandidateName"
            )

            candidate_party = ballot.get(
                "firstVotePartyName"
            )


            if candidacy_id:

                candidacy_id = str(
                    candidacy_id
                )

                if candidacy_id not in first_votes:

                    first_votes[
                        candidacy_id
                    ] = {
                        "candidacyId":
                            candidacy_id,

                        "name":
                            candidate_name
                            or "Unbekannt",

                        "party":
                            candidate_party
                            or "Parteilos",

                        "votes":
                            0,
                    }


                first_votes[
                    candidacy_id
                ]["votes"] += 1

                first_vote_total += 1


            # ----------------------------------------------
            # ZWEITSTIMME
            # ----------------------------------------------

            party_id = ballot.get(
                "secondVotePartyId"
            )

            party_short_name = ballot.get(
                "secondVotePartyShortName"
            )

            party_name = ballot.get(
                "secondVotePartyName"
            )


            if party_id:

                party_id = str(
                    party_id
                )

                if party_id not in second_votes:

                    second_votes[
                        party_id
                    ] = {
                        "partyId":
                            party_id,

                        "shortName":
                            party_short_name
                            or party_name
                            or "Unbekannt",

                        "name":
                            party_name
                            or party_short_name
                            or "Unbekannt",

                        "votes":
                            0,
                    }


                second_votes[
                    party_id
                ]["votes"] += 1

                second_vote_total += 1


            # ----------------------------------------------
            # WAHLKREIS
            # ----------------------------------------------

            wahlkreis_nummer = ballot.get(
                "wahlkreisNummer"
            )

            wahlkreis_name = ballot.get(
                "wahlkreisName"
            )

            bundesland = ballot.get(
                "bundesland"
            )


            if wahlkreis_nummer is not None:

                try:
                    wahlkreis_nummer = int(
                        wahlkreis_nummer
                    )

                except (
                    TypeError,
                    ValueError,
                ):
                    wahlkreis_nummer = None


            if wahlkreis_nummer is not None:

                key = str(
                    wahlkreis_nummer
                )

                if key not in constituencies:

                    constituencies[key] = {
                        "nummer":
                            wahlkreis_nummer,

                        "name":
                            wahlkreis_name
                            or "Unbekannt",

                        "bundesland":
                            bundesland
                            or "Unbekannt",

                        "ballots":
                            0,
                    }


                constituencies[
                    key
                ]["ballots"] += 1


            # ----------------------------------------------
            # BUNDESLAND
            # ----------------------------------------------

            if bundesland:

                bundesland = str(
                    bundesland
                )

                if bundesland not in states:

                    states[bundesland] = {
                        "name":
                            bundesland,

                        "ballots":
                            0,
                    }


                states[
                    bundesland
                ]["ballots"] += 1


        # ==================================================
        # ERSTSTIMMEN FORMATIEREN
        # ==================================================

        first_vote_results = list(
            first_votes.values()
        )

        for result in first_vote_results:

            result["percentage"] = (
                self._percentage(
                    result["votes"],
                    first_vote_total,
                )
            )


        first_vote_results.sort(
            key=lambda result: (
                -result["votes"],
                result["name"].lower(),
            )
        )


        # ==================================================
        # ZWEITSTIMMEN FORMATIEREN
        # ==================================================

        second_vote_results = list(
            second_votes.values()
        )

        for result in second_vote_results:

            result["percentage"] = (
                self._percentage(
                    result["votes"],
                    second_vote_total,
                )
            )


        second_vote_results.sort(
            key=lambda result: (
                -result["votes"],
                result["shortName"].lower(),
            )
        )


        # ==================================================
        # WAHLKREISE FORMATIEREN
        # ==================================================

        constituency_results = list(
            constituencies.values()
        )

        for result in constituency_results:

            result["percentage"] = (
                self._percentage(
                    result["ballots"],
                    total_ballots,
                )
            )


        constituency_results.sort(
            key=lambda result:
                result["nummer"]
        )


        # ==================================================
        # BUNDESLÄNDER FORMATIEREN
        # ==================================================

        state_results = list(
            states.values()
        )

        for result in state_results:

            result["percentage"] = (
                self._percentage(
                    result["ballots"],
                    total_ballots,
                )
            )


        state_results.sort(
            key=lambda result: (
                -result["ballots"],
                result["name"].lower(),
            )
        )


        # ==================================================
        # ERGEBNIS
        # ==================================================

        return {
            "electionId":
                election_id,

            "totalBallots":
                total_ballots,

            "firstVote": {
                "total":
                    first_vote_total,

                "results":
                    first_vote_results,
            },

            "secondVote": {
                "total":
                    second_vote_total,

                "results":
                    second_vote_results,
            },

            "statistics": {
                "representedConstituencies":
                    len(
                        constituency_results
                    ),

                "representedStates":
                    len(
                        state_results
                    ),

                "constituencies":
                    constituency_results,

                "states":
                    state_results,
            },
        }