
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

with (BASE_DIR / "test_overall_proof.json").open(
    "r", encoding="utf-8"
) as file:
    data = json.load(file)

election_id = data["electionId"]
public_key = crypto.get_public_key(election_id)

if public_key is None:
    raise ValueError("Öffentlicher Schlüssel fehlt.")

p = int(public_key["p"])
q = int(public_key["q"])
g = int(public_key["g"])


def verify(ballot):

    return zkp.verify_overall_proof(
        votes=ballot["votes"],
        proof=ballot["overallProof"],
        public_key=public_key,
        election_id=election_id,
        ballot_context=data["ballotContext"],
        option_ids=data["optionIds"],
    )


# Test 1: Gültiger Stimmzettel

assert verify(data)

print("Gültiger Stimmzettel akzeptiert!")


# Test 2: Manipulierter Overall Proof

modified = copy.deepcopy(data)

modified["overallProof"]["response"] = str(
    (int(modified["overallProof"]["response"]) + 1) % q
)

assert not verify(modified)

print("Manipulierter Overall Proof abgelehnt!")


# Test 3: Manipulierte verschlüsselte Stimme

modified = copy.deepcopy(data)

modified["votes"][0]["beta"] = str(
    (int(modified["votes"][0]["beta"]) * g) % p
)

assert not verify(modified)

print("Manipulierte Stimme abgelehnt!")


# Test 4: Fehlende Stimme

modified = copy.deepcopy(data)

modified["votes"].pop()

assert not verify(modified)

print("Unvollständiger Stimmzettel abgelehnt!")


# Test 5: Zusätzliche Stimme

modified = copy.deepcopy(data)

modified["votes"].append(
    copy.deepcopy(modified["votes"][0])
)

assert not verify(modified)

print("Zusätzliche Stimme abgelehnt!")


# Test 6: Vertauschte Stimmen

modified = copy.deepcopy(data)

modified["votes"][0], modified["votes"][1] = (
    modified["votes"][1],
    modified["votes"][0],
)

assert not verify(modified)

print("Vertauschte Stimmen abgelehnt!")


# Test 7: Fehlender Overall Proof

modified = copy.deepcopy(data)

modified["overallProof"] = {}

assert not verify(modified)

print("Fehlender Overall Proof abgelehnt!")


print("\nAlle Overall-Proof-Tests bestanden!")
