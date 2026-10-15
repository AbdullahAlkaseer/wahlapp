import csv
import json
from pathlib import Path


class PartyListService:

    STATE_CODES = {
        "Schleswig-Holstein": "SH",
        "Mecklenburg-Vorpommern": "MV",
        "Hamburg": "HH",
        "Niedersachsen": "NI",
        "Bremen": "HB",
        "Brandenburg": "BB",
        "Sachsen-Anhalt": "ST",
        "Berlin": "BE",
        "Nordrhein-Westfalen": "NW",
        "Sachsen": "SN",
        "Hessen": "HE",
        "Thüringen": "TH",
        "Rheinland-Pfalz": "RP",
        "Bayern": "BY",
        "Baden-Württemberg": "BW",
        "Saarland": "SL",
    }

    def __init__(self, elections_dir):
        self.elections_dir = Path(elections_dir)
        self.cache = {}

    def _load_config(self, election_id):
        config_path = (
            self.elections_dir
            / election_id
            / "election.json"
        )

        if not config_path.exists():
            raise FileNotFoundError(
                f"Die Wahl '{election_id}' wurde nicht gefunden."
            )

        with config_path.open(
            "r",
            encoding="utf-8",
        ) as file:
            return json.load(file)

    def _read_csv(self, path, required_column):
        if not path.exists():
            raise FileNotFoundError(
                f"Wahldatei nicht gefunden: {path}"
            )

        with path.open(
            "r",
            encoding="utf-8-sig",
            newline="",
        ) as file:

            rows = list(
                csv.reader(
                    file,
                    delimiter=";",
                )
            )

        header_index = None

        for index, row in enumerate(rows):

            cleaned_row = [
                value.strip()
                for value in row
            ]

            if required_column in cleaned_row:
                header_index = index
                break

        if header_index is None:
            raise ValueError(
                f"Die erwartete Spalte "
                f"'{required_column}' fehlt in "
                f"{path.name}."
            )

        headers = [
            value.strip()
            for value in rows[header_index]
        ]

        result = []

        for row in rows[header_index + 1:]:

            if not row:
                continue

            if row[0].strip().startswith("#"):
                continue

            if len(row) < len(headers):
                row = row + (
                    [""] * (
                        len(headers)
                        - len(row)
                    )
                )

            item = {}

            for index, header in enumerate(headers):

                if not header:
                    continue

                item[header] = (
                    row[index].strip()
                )

            result.append(item)

        return result

    def get_party_lists(
        self,
        election_id,
        bundesland,
    ):

        cache_key = (
            election_id,
            bundesland,
        )

        if cache_key in self.cache:
            return self.cache[cache_key]

        state_code = self.STATE_CODES.get(
            bundesland
        )

        if state_code is None:
            raise ValueError(
                f"Unbekanntes Bundesland: "
                f"{bundesland}"
            )

        config = self._load_config(
            election_id
        )

        sources = config.get(
            "sources",
            {}
        )

        parties_source = sources.get(
            "parties"
        )

        order_source = sources.get(
            "party_order_states"
        )

        if parties_source is None:
            raise ValueError(
                "Die Parteien-Quelle fehlt "
                "in election.json."
            )

        if order_source is None:
            raise ValueError(
                "Die Landeslisten-Quelle fehlt "
                "in election.json."
            )

        raw_dir = (
            self.elections_dir
            / election_id
            / "raw"
        )

        parties_path = (
            raw_dir
            / parties_source["filename"]
        )

        order_path = (
            raw_dir
            / order_source["filename"]
        )

        parties_rows = self._read_csv(
            parties_path,
            "Gruppenschluessel",
        )

        order_rows = self._read_csv(
            order_path,
            "GruppennameKurz",
        )

        # --------------------------------------------------
        # Echte Parteien nach Gruppenschlüssel speichern
        # --------------------------------------------------

        parties_by_id = {}

        for row in parties_rows:

            group_id = row.get(
                "Gruppenschluessel",
                "",
            )

            group_type = row.get(
                "Gruppenart_XML",
                "",
            )

            # Nur echte Parteien übernehmen.
            #
            # Dadurch werden beispielsweise
            # System-Gruppen wie:
            #
            # Wahlberechtigte
            # Wählende
            # Ungültige
            # Gültige
            # Übrige
            #
            # automatisch ausgeschlossen.
            if group_type != "PARTEI":
                continue

            if not group_id:
                continue

            if group_id in parties_by_id:
                raise ValueError(
                    f"Doppelter Gruppenschlüssel "
                    f"in Parteien-Datei: {group_id}"
                )

            parties_by_id[group_id] = row

        # --------------------------------------------------
        # Landeslisten des gewünschten Bundeslandes
        # --------------------------------------------------

        party_lists = []

        used_ids = set()
        used_positions = set()

        for row in order_rows:

            position_text = row.get(
                state_code,
                "",
            )

            try:
                position = int(
                    position_text
                )

            except (ValueError, TypeError):
                continue

            # Negative und Null-Werte sind
            # keine normalen Listenplätze.
            if position <= 0:
                continue

            group_id = row.get(
                "Gruppenschluessel",
                "",
            )

            if not group_id:
                continue

            # Der entscheidende Filter:
            # Nur Gruppen verwenden, die in der
            # offiziellen Parteien-Datei als
            # PARTEI gekennzeichnet sind.
            if group_id not in parties_by_id:
                continue

            if group_id in used_ids:
                raise ValueError(
                    f"Doppelte Partei gefunden: "
                    f"{group_id}"
                )

            if position in used_positions:
                raise ValueError(
                    f"Doppelter Listenplatz "
                    f"gefunden: {position}"
                )

            used_ids.add(
                group_id
            )

            used_positions.add(
                position
            )

            party_data = (
                parties_by_id[group_id]
            )

            short_name = (
                party_data.get(
                    "GruppennameKurz",
                    "",
                )
                or row.get(
                    "GruppennameKurz",
                    "",
                )
            )

            full_name = (
                party_data.get(
                    "Gruppenname",
                    "",
                )
                or row.get(
                    "Gruppenname",
                    "",
                )
            )

            if not short_name:
                raise ValueError(
                    f"Partei {group_id} hat "
                    f"keine Kurzbezeichnung."
                )

            if not full_name:
                raise ValueError(
                    f"Partei {group_id} hat "
                    f"keinen Namen."
                )

            party_lists.append({
                "id": group_id,
                "shortName": short_name,
                "name": full_name,
                "position": position,
            })

        party_lists.sort(
            key=lambda party:
                party["position"]
        )

        if not party_lists:
            raise ValueError(
                f"Für {bundesland} wurden "
                f"keine Landeslisten gefunden."
            )

        result = {
            "electionId": election_id,
            "bundesland": bundesland,
            "stateCode": state_code,

            "source": {
                "provider":
                    order_source["provider"],

                "filename":
                    order_source["filename"],
            },

            "partyLists": party_lists,
        }

        self.cache[cache_key] = result

        return result