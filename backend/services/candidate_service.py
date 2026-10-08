import requests


class CandidateService:

    def __init__(self, election_date):
        self.base_url = "https://www.abgeordnetenwatch.de/api/v2"

        # Bundestag
        self.parliament_id = 5

        # Zum Beispiel Bundestagswahl 2025
        self.election_date = election_date

        # Wird später automatisch ermittelt
        self.parliament_period_id = None

        # Damit derselbe Wahlkreis nicht ständig neu geladen wird
        self.cache = {}

        self.session = requests.Session()

        self.session.headers.update({
            "User-Agent": "WahlApp-University-Project/1.0"
        })


    # ==========================================
    # WAHL BEI ABGEORDNETENWATCH FINDEN
    # ==========================================

    def get_election_id(self):

        # Wenn wir die ID bereits kennen,
        # müssen wir die API nicht erneut fragen.
        if self.parliament_period_id is not None:
            return self.parliament_period_id

        response = self.session.get(
            f"{self.base_url}/parliament-periods",
            params={
                "parliament": self.parliament_id,
                "type": "election",
                "election_date": self.election_date,
            },
            timeout=10,
        )

        response.raise_for_status()

        data = response.json()

        elections = data.get("data", [])

        # Sicherheit:
        # wirklich die gewünschte Wahl suchen
        for election in elections:

            if (
                election.get("type") == "election"
                and election.get("election_date")
                == self.election_date
            ):
                self.parliament_period_id = election["id"]

                return self.parliament_period_id

        raise Exception(
            "Die Bundestagswahl wurde "
            "bei abgeordnetenwatch nicht gefunden."
        )


    # ==========================================
    # DIREKTKANDIDATEN LADEN
    # ==========================================

    def get_candidates(self, wahlkreis_nummer):

        # Wahlkreisnummer sicher als Integer
        wahlkreis_nummer = int(wahlkreis_nummer)

        # Haben wir die Kandidaten schon geladen?
        if wahlkreis_nummer in self.cache:
            return self.cache[wahlkreis_nummer]

        election_id = self.get_election_id()

        response = self.session.get(
            f"{self.base_url}/candidacies-mandates",
            params={
                "parliament_period": election_id,
                "type": "candidacy",
                "constituency_nr": wahlkreis_nummer,
                "current_on": self.election_date,
            },
            timeout=10,
        )

        response.raise_for_status()

        data = response.json()

        results = data.get("data", [])

        candidates = []

        # Doppelte Kandidaten verhindern
        seen = set()

        for item in results:

            politician = item.get("politician") or {}
            party = item.get("party") or {}

            politician_id = politician.get("id")

            name = politician.get("label")

            party_name = party.get("label")

            if not party_name:
                party_name = "Parteilos"

            if not name:
                continue

            # Falls derselbe Kandidat doppelt auftaucht
            if politician_id in seen:
                continue

            seen.add(politician_id)

            candidates.append({
                "name": name,
                "party": party_name,
            })

        # Alphabetisch sortieren
        candidates.sort(
            key=lambda candidate: (
                candidate["party"].lower(),
                candidate["name"].lower(),
            )
        )

        # Im Speicher zwischenspeichern
        self.cache[wahlkreis_nummer] = candidates

        return candidates