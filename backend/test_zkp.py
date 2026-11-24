
import json
import copy
from pathlib import Path

import firebase_admin
from firebase_admin import credentials, firestore

from services.election_crypto_service import ElectionCryptoService
from services.election_zkp_service import ElectionZKPService

BASE_DIR = Path(__file__).resolve().parent

cred = credentials.Certificate(
    str(BASE_DIR / "serviceAccountKey.json")
)

firebase_admin.initialize_app(cred)

db = firestore.client()

crypto = ElectionCryptoService(db=db)
zkp = ElectionZKPService()

with (BASE_DIR / "test_zkp_votes.json").open(
    "r", encoding="utf-8"
) as file:
    data = json.load(file)

election_id = data["electionId"]

public_key = crypto.get_public_key(election_id)

if public_key is None:
    raise ValueError("Öffentlicher Schlüssel fehlt.")


def verify(vote, context=None, election=None):

    return zkp.verify_individual_proof(
        alpha=vote["alpha"],
        beta=vote["beta"],
        proof=vote["proof"],
        public_key=public_key,
        election_id=(
            election_id if election is None else election
        ),
        ballot_context=(
            vote["ballotContext"]
            if context is None else context
        ),
    )


# Test 1: Gültige Beweise

for index, vote in enumerate(data["votes"], start=1):

    assert verify(vote), "Gültiger Beweis abgelehnt!"

    print(f"Teststimme {index}: Beweis gültig!")


original = data["votes"][0]

p = int(public_key["p"])
q = int(public_key["q"])
g = int(public_key["g"])


# Test 2: Manipulierte Stimme

modified = copy.deepcopy(original)

modified["beta"] = str(
    (int(modified["beta"]) * g) % p
)

assert not verify(modified)

print("Manipulierte Stimme abgelehnt!")


# Test 3: Manipulierter Beweis

modified = copy.deepcopy(original)

modified["proof"][0]["response"] = str(
    (int(modified["proof"][0]["response"]) + 1) % q
)

assert not verify(modified)

print("Manipulierter Beweis abgelehnt!")


# Test 4: Falscher Wahlkontext

assert not verify(
    original,
    context="falsche_partei",
)

print("Falscher Wahlkontext abgelehnt!")


# Test 5: Falsche Wahl-ID

assert not verify(
    original,
    election="andere_wahl",
)

print("Falsche Wahl-ID abgelehnt!")


# Test 6: Fehlender Beweis

modified = copy.deepcopy(original)

modified["proof"] = []

assert not verify(modified)

print("Fehlender Beweis abgelehnt!")


print("\nAlle ZKP-Tests bestanden!")
