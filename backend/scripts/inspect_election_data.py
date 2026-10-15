import csv
from pathlib import Path


BACKEND_DIR = Path(__file__).resolve().parents[1]

RAW_DIR = (
    BACKEND_DIR
    / "data"
    / "elections"
    / "btw_2025"
    / "raw"
)

FILES = [
    "btw25_parteien.csv",
    "btw25_parteireihenfolge_laender.csv",
]


def inspect_csv(filename):
    path = RAW_DIR / filename

    print()
    print("=" * 70)
    print(filename)
    print("=" * 70)

    if not path.exists():
        print("FEHLER: Datei wurde nicht gefunden:")
        print(path)
        return

    # Die Dateien der Bundeswahlleiterin können unterschiedliche
    # CSV-Trennzeichen verwenden. Deshalb erkennen wir das automatisch.
    with path.open(
        "r",
        encoding="utf-8-sig",
        newline="",
    ) as file:

        sample = file.read(5000)
        file.seek(0)

        try:
            dialect = csv.Sniffer().sniff(
                sample,
                delimiters=";,|\t",
            )
        except csv.Error:
            dialect = csv.excel
            dialect.delimiter = ";"

        reader = csv.reader(
            file,
            dialect,
        )

        rows = list(reader)

    if not rows:
        print("Die Datei ist leer.")
        return

    print("Trennzeichen:")
    print(repr(dialect.delimiter))

    print()
    print("Spalten:")
    for index, column in enumerate(rows[0], start=1):
        print(f"{index}: {column}")

    print()
    print("Erste 10 Datenzeilen:")

    for row in rows[1:11]:
        print(row)

    print()
    print("Anzahl Datenzeilen:")
    print(len(rows) - 1)


def main():
    for filename in FILES:
        inspect_csv(filename)


if __name__ == "__main__":
    main()