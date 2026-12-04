import json
import copy
import time
from pathlib import Path
from urllib.request import urlopen

from services.election_zkp_service import ElectionZKPService


ELECTION_ID = "btw_2025_test"

path = Path(__file__).parent / "test_native_ballot.json"

with path.open("r", encoding="utf-8-sig") as file:
    data = json.load(file)

# Öffentlichen Schlüssel vom Backend laden

url = (
    "http://127.0.0.1:5000/elections/"
    f"{ELECTION_ID}/public-key"
)

with urlopen(url, timeout=15) as response:
    key_data = json.load(response)

public_key = key_data["publicKey"]

if data["electionId"] != ELECTION_ID:
    raise ValueError("Falsche Wahl-ID.")

# Öffentliche Schlüssel vergleichen

for field in ["p", "q", "g", "y"]:
    if str(public_key[field]) != str(data["publicKey"][field]):
        raise ValueError(f"Schlüsselparameter {field} stimmt nicht überein.")

    print(f"[OK] {field} stimmt überein")

print("Öffentlicher Schlüssel stimmt überein.")
print()

zkp = ElectionZKPService()

q = int(public_key["q"])


def verify(section, election_id=ELECTION_ID):
    return zkp.verify_overall_proof(
        votes=section["ballot"]["votes"],
        proof=section["ballot"]["overallProof"],
        public_key=public_key,
        election_id=election_id,
        ballot_context=section["ballotContext"],
        option_ids=section["optionIds"],
    )


def check(name, section, expected, election_id=ELECTION_ID):
    start = time.perf_counter()

    result = verify(section, election_id)

    duration = time.perf_counter() - start

    if result != expected:
        raise AssertionError(
            f"{name}: Erwartet {expected}, erhalten {result}"
        )

    print(f"[OK] {name} ({duration:.3f} Sekunden)")


first = data["firstVote"]
second = data["secondVote"]

# Erwartete Testkonfiguration überprüfen

if first["optionIds"] != [f"candidate_{i}" for i in range(9)]:
    raise ValueError("Ungültige Erststimmenoptionen.")

if second["optionIds"] != [f"party_{i}" for i in range(18)]:
    raise ValueError("Ungültige Zweitstimmenoptionen.")

if first["ballotContext"] != "benchmark_first_vote":
    raise ValueError("Ungültiger Erststimmenkontext.")

if second["ballotContext"] != "benchmark_second_vote":
    raise ValueError("Ungültiger Zweitstimmenkontext.")


print("===== GÜLTIGE STIMMEN =====")

check("Gültige Erststimme", first, True)
check("Gültige Zweitstimme", second, True)


print()
print("===== MANIPULATIONSTESTS =====")

# Test 1: Individual Proof manipulieren

modified = copy.deepcopy(first)

proof = modified["ballot"]["votes"][0]["proof"][0]

proof["response"] = str(
    (int(proof["response"]) + 1) % q
)

check("Manipulierter Individual Proof", modified, False)


# Test 2: Overall Proof manipulieren

modified = copy.deepcopy(first)

proof = modified["ballot"]["overallProof"]

proof["response"] = str(
    (int(proof["response"]) + 1) % q
)

check("Manipulierter Overall Proof", modified, False)


# Test 3: Falscher Wahlkontext

modified = copy.deepcopy(first)
modified["ballotContext"] = "wrong_context"

check("Falscher Wahlkontext", modified, False)


# Test 4: Fehlende Wahloption

modified = copy.deepcopy(first)
modified["ballot"]["votes"].pop()

check("Fehlende Wahloption", modified, False)


# Test 5: Vertauschte Wahloptionen

modified = copy.deepcopy(first)

votes = modified["ballot"]["votes"]
votes[0], votes[1] = votes[1], votes[0]

check("Vertauschte Wahloptionen", modified, False)


# Test 6: Falsche Wahl-ID

check(
    "Falsche Wahl-ID",
    first,
    False,
    election_id="wrong_election",
)


# Test 7: Manipulierter verschlüsselter Wert

modified = copy.deepcopy(first)

vote = modified["ballot"]["votes"][0]

p = int(public_key["p"])
g = int(public_key["g"])

vote["beta"] = str(
    (int(vote["beta"]) * g) % p
)

check("Manipulierter verschlüsselter Wert", modified, False)


print()
print("========================================")
print("ALLE NATIVE ZKP TESTS BESTANDEN")
print("========================================")