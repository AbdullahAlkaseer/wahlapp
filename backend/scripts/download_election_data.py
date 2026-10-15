import hashlib
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

import requests


BACKEND_DIR = Path(__file__).resolve().parents[1]
ELECTIONS_DIR = BACKEND_DIR / "data" / "elections"


def calculate_sha256(data):
    return hashlib.sha256(data).hexdigest()


def load_election_config(election_id):
    config_path = (
        ELECTIONS_DIR
        / election_id
        / "election.json"
    )

    if not config_path.exists():
        raise FileNotFoundError(
            f"Wahl-Konfiguration nicht gefunden: {config_path}"
        )

    with config_path.open(
        "r",
        encoding="utf-8",
    ) as file:
        return json.load(file)


def download_source(source_name, source, raw_dir):
    url = source["url"]
    filename = source["filename"]
    provider = source["provider"]

    print()
    print(f"Lade: {source_name}")
    print(f"Quelle: {provider}")
    print(f"URL: {url}")

    response = requests.get(
        url,
        timeout=30,
        headers={
            "User-Agent": "WahlApp-University-Project/1.0"
        },
    )

    response.raise_for_status()

    data = response.content

    if not data:
        raise ValueError(
            f"Die Datei {filename} ist leer."
        )

    new_hash = calculate_sha256(data)

    target = raw_dir / filename

    if target.exists():
        old_data = target.read_bytes()
        old_hash = calculate_sha256(old_data)

        if old_hash == new_hash:
            print(
                f"{filename} ist bereits aktuell."
            )

            return {
                "provider": provider,
                "url": url,
                "filename": filename,
                "sha256": new_hash,
                "size": len(data),
                "changed": False,
            }

        raise RuntimeError(
            f"""
Die offizielle Quelldatei {filename} hat sich geändert.

Alte SHA256:
{old_hash}

Neue SHA256:
{new_hash}

Die vorhandene Datei wurde NICHT überschrieben.
Bitte die Änderung zuerst prüfen.
"""
        )

    target.write_bytes(data)

    print(f"Gespeichert: {target}")

    return {
        "provider": provider,
        "url": url,
        "filename": filename,
        "sha256": new_hash,
        "size": len(data),
        "changed": True,
    }


def main():
    if len(sys.argv) != 2:
        print(
            "Verwendung:"
            "\npython scripts/download_election_data.py btw_2025"
        )
        raise SystemExit(1)

    election_id = sys.argv[1]

    config = load_election_config(election_id)

    election_dir = ELECTIONS_DIR / election_id
    raw_dir = election_dir / "raw"

    raw_dir.mkdir(
        parents=True,
        exist_ok=True,
    )

    sources = config.get("sources")

    if not sources:
        raise ValueError(
            "In election.json wurden keine Quellen definiert."
        )

    manifest = {
        "electionId": config["id"],
        "downloadedAt": datetime.now(
            timezone.utc
        ).isoformat(),
        "sources": {},
    }

    for source_name, source in sources.items():
        result = download_source(
            source_name,
            source,
            raw_dir,
        )

        manifest["sources"][source_name] = result

    manifest_path = (
        election_dir
        / "source_manifest.json"
    )

    with manifest_path.open(
        "w",
        encoding="utf-8",
    ) as file:
        json.dump(
            manifest,
            file,
            ensure_ascii=False,
            indent=2,
        )

    print()
    print("Download erfolgreich.")
    print(
        "Quelleninformationen gespeichert in:"
    )
    print(manifest_path)


if __name__ == "__main__":
    main()