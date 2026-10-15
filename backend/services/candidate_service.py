import json
from datetime import datetime, timezone
from pathlib import Path

import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry


class CandidateService:

    def __init__(self, election_date):
        self.base_url = "https://www.abgeordnetenwatch.de/api/v2"

        self.parliament_id = 5
        self.election_date = election_date

        self.parliament_period_id = None
        self.memory_cache = {}

        self.cache_dir = (
            Path(__file__).resolve().parent.parent
            / "data"
            / "cache"
            / "candidates"
            / self.election_date
        )

        self.cache_dir.mkdir(
            parents=True,
            exist_ok=True,
        )

        # --------------------------------------------------
        # HTTP Session mit automatischen Wiederholungen
        # --------------------------------------------------

        self.session = requests.Session()

        retry_strategy = Retry(
            total=5,
            backoff_factor=2,
            status_forcelist=[
                429,
                500,
                502,
                503,
                504,
            ],
            allowed_methods=[
                "GET"
            ],
            respect_retry_after_header=True,
        )

        adapter = HTTPAdapter(
            max_retries=retry_strategy
        )

        self.session.mount(
            "https://",
            adapter,
        )

        self.session.mount(
            "http://",
            adapter,
        )

        self.session.headers.update({
            "User-Agent":
                "WahlApp-University-Project/1.0"
        })


    # ==================================================
    # JSON CACHE
    # ==================================================

    def _read_json_file(self, path):

        if not path.exists():
            return None

        try:
            with path.open(
                "r",
                encoding="utf-8",
            ) as file:
                return json.load(file)

        except (
            json.JSONDecodeError,
            OSError,
        ):
            return None


    def _write_json_file(
        self,
        path,
        data,
    ):

        temp_path = path.with_suffix(
            path.suffix + ".tmp"
        )

        with temp_path.open(
            "w",
            encoding="utf-8",
        ) as file:

            json.dump(
                data,
                file,
                ensure_ascii=False,
                indent=2,
            )

        temp_path.replace(path)


    def _candidate_cache_path(
        self,
        wahlkreis_nummer,
    ):

        return (
            self.cache_dir
            / f"{wahlkreis_nummer}.json"
        )


    def _clean_text(
        self,
        value,
    ):

        if value is None:
            return None

        return (
            str(value)
            .replace("\u00ad", "")
            .strip()
        )


    # ==================================================
    # WAHL-ID
    # ==================================================

    def get_election_id(self):

        # RAM
        if (
            self.parliament_period_id
            is not None
        ):
            return self.parliament_period_id

        election_cache_path = (
            self.cache_dir
            / "_election.json"
        )

        # Datei-Cache
        cached_data = self._read_json_file(
            election_cache_path
        )

        if cached_data:

            if (
                cached_data.get(
                    "electionDate"
                )
                == self.election_date
            ):

                cached_id = (
                    cached_data.get(
                        "parliamentPeriodId"
                    )
                )

                if cached_id is not None:

                    self.parliament_period_id = int(
                        cached_id
                    )

                    return (
                        self.parliament_period_id
                    )

        # Externe API
        response = self.session.get(
            f"{self.base_url}/parliament-periods",
            params={
                "parliament":
                    self.parliament_id,

                "type":
                    "election",

                "election_date":
                    self.election_date,
            },
            timeout=30,
        )

        response.raise_for_status()

        data = response.json()

        elections = data.get(
            "data",
            [],
        )

        for election in elections:

            if (
                election.get("type")
                == "election"
                and
                election.get(
                    "election_date"
                )
                == self.election_date
            ):

                self.parliament_period_id = int(
                    election["id"]
                )

                self._write_json_file(
                    election_cache_path,
                    {
                        "electionDate":
                            self.election_date,

                        "parliamentPeriodId":
                            self.parliament_period_id,

                        "source":
                            "abgeordnetenwatch",

                        "downloadedAt":
                            datetime.now(
                                timezone.utc
                            ).isoformat(),
                    },
                )

                return (
                    self.parliament_period_id
                )

        raise RuntimeError(
            "Die Bundestagswahl wurde "
            "nicht gefunden."
        )


    # ==================================================
    # DIREKTKANDIDATEN
    # ==================================================

    def get_candidates(
        self,
        wahlkreis_nummer,
    ):

        wahlkreis_nummer = int(
            wahlkreis_nummer
        )

        # --------------------------------------------------
        # 1. RAM CACHE
        # --------------------------------------------------

        if (
            wahlkreis_nummer
            in self.memory_cache
        ):

            return self.memory_cache[
                wahlkreis_nummer
            ]

        cache_path = (
            self._candidate_cache_path(
                wahlkreis_nummer
            )
        )

        # --------------------------------------------------
        # 2. DATEI CACHE
        # --------------------------------------------------

        cached_data = self._read_json_file(
            cache_path
        )

        if cached_data:

            cached_candidates = (
                cached_data.get(
                    "candidates"
                )
            )

            if (
                cached_data.get(
                    "electionDate"
                )
                == self.election_date
                and
                cached_data.get(
                    "wahlkreis"
                )
                == wahlkreis_nummer
                and
                isinstance(
                    cached_candidates,
                    list,
                )
                and
                len(cached_candidates) > 0
            ):

                self.memory_cache[
                    wahlkreis_nummer
                ] = cached_candidates

                print(
                    f"Kandidaten Wahlkreis "
                    f"{wahlkreis_nummer}: "
                    f"aus Cache geladen"
                )

                return cached_candidates

        # --------------------------------------------------
        # 3. API NUR WENN CACHE FEHLT
        # --------------------------------------------------

        print(
            f"Kandidaten Wahlkreis "
            f"{wahlkreis_nummer}: "
            f"werden von API geladen"
        )

        election_id = (
            self.get_election_id()
        )

        response = self.session.get(
            f"{self.base_url}/candidacies-mandates",
            params={
                "parliament_period":
                    election_id,

                "type":
                    "candidacy",

                "constituency_nr":
                    wahlkreis_nummer,

                "current_on":
                    self.election_date,
            },
            timeout=30,
        )

        response.raise_for_status()

        data = response.json()

        results = data.get(
            "data",
            [],
        )

        candidates = []

        seen_candidacies = set()

        for item in results:

            candidacy_id = item.get(
                "id"
            )

            politician = (
                item.get("politician")
                or {}
            )

            party = (
                item.get("party")
                or {}
            )

            politician_id = (
                politician.get("id")
            )

            party_id = (
                party.get("id")
            )

            name = self._clean_text(
                politician.get("label")
            )

            party_name = self._clean_text(
                party.get("label")
            )

            if not party_name:
                party_name = "Parteilos"

            if candidacy_id is None:
                continue

            if not name:
                continue

            candidacy_id = str(
                candidacy_id
            )

            if (
                candidacy_id
                in seen_candidacies
            ):
                continue

            seen_candidacies.add(
                candidacy_id
            )

            candidates.append({
                "candidacyId":
                    candidacy_id,

                "politicianId":
                    (
                        str(politician_id)
                        if politician_id
                        is not None
                        else None
                    ),

                "partyId":
                    (
                        str(party_id)
                        if party_id
                        is not None
                        else None
                    ),

                "name":
                    name,

                "party":
                    party_name,
            })

        if not candidates:
            raise RuntimeError(
                "Keine Kandidaturen gefunden."
            )

        candidates.sort(
            key=lambda candidate: (
                candidate["party"].lower(),
                candidate["name"].lower(),
            )
        )

        # --------------------------------------------------
        # 4. ERFOLGREICHE DATEN DAUERHAFT SPEICHERN
        # --------------------------------------------------

        self._write_json_file(
            cache_path,
            {
                "electionDate":
                    self.election_date,

                "wahlkreis":
                    wahlkreis_nummer,

                "source": {
                    "provider":
                        "abgeordnetenwatch",

                    "endpoint":
                        "candidacies-mandates",
                },

                "downloadedAt":
                    datetime.now(
                        timezone.utc
                    ).isoformat(),

                "candidateCount":
                    len(candidates),

                "candidates":
                    candidates,
            },
        )

        self.memory_cache[
            wahlkreis_nummer
        ] = candidates

        print(
            f"Kandidaten Wahlkreis "
            f"{wahlkreis_nummer}: "
            f"Cache gespeichert"
        )

        return candidates