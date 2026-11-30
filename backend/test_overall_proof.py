
import json
import secrets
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
def create_invalid_ballot(values):

    y = int(public_key["y"])

    votes = []

    alpha_total = 1
    beta_total = 1
    randomness_total = 0

    for option_id, value in zip(
        data["optionIds"], values
    ):

        r = secrets.randbelow(q - 1) + 1

        alpha = pow(g, r, p)
        beta = (pow(y, r, p) * pow(g, value, p)) % p

        context = json.dumps(
            [data["ballotContext"], option_id],
            separators=(",", ":"),
            ensure_ascii=False,
        )

        a = [0, 0]
        b = [0, 0]
        c = [0, 0]
        s = [0, 0]

        fake = 1 - value

        c[fake] = secrets.randbelow(q)
        s[fake] = secrets.randbelow(q)

        adjusted = (
            beta * pow(pow(g, fake, p), -1, p)
        ) % p

        a[fake] = (
            pow(g, s[fake], p)
            * pow(pow(alpha, c[fake], p), -1, p)
        ) % p

        b[fake] = (
            pow(y, s[fake], p)
            * pow(pow(adjusted, c[fake], p), -1, p)
        ) % p

        w = secrets.randbelow(q - 1) + 1

        a[value] = pow(g, w, p)
        b[value] = pow(y, w, p)

        challenge = zkp._challenge(
            [
                "wahl-app-zkp-individual-v1",
                election_id,
                context,
                p, q, g, y,
                alpha, beta,
                a[0], b[0],
                a[1], b[1],
            ],
            q,
        )

        c[value] = (challenge - c[fake]) % q
        s[value] = (w + c[value] * r) % q

        vote = {
            "alpha": str(alpha),
            "beta": str(beta),
            "proof": [
                {
                    "a": str(a[i]),
                    "b": str(b[i]),
                    "challenge": str(c[i]),
                    "response": str(s[i]),
                }
                for i in range(2)
            ],
        }

        assert zkp.verify_individual_proof(
            alpha=vote["alpha"],
            beta=vote["beta"],
            proof=vote["proof"],
            public_key=public_key,
            election_id=election_id,
            ballot_context=context,
        )

        votes.append(vote)

        alpha_total = (alpha_total * alpha) % p
        beta_total = (beta_total * beta) % p
        randomness_total = (randomness_total + r) % q

    w = secrets.randbelow(q - 1) + 1

    a = pow(g, w, p)
    b = pow(y, w, p)

    challenge = zkp._challenge(
        [
            "wahl-app-zkp-overall-v1",
            election_id,
            data["ballotContext"],
            p, q, g, y,
            len(data["optionIds"]),
            *data["optionIds"],
            alpha_total,
            beta_total,
            a, b,
        ],
        q,
    )

    response = (
        w + challenge * randomness_total
    ) % q

    return {
        "votes": votes,
        "overallProof": {
            "a": str(a),
            "b": str(b),
            "challenge": str(challenge),
            "response": str(response),
        },
    }


# Zwei Parteien gewählt

ballot = create_invalid_ballot([1, 1, 0, 0])

assert not verify(ballot)

print("Zwei gewählte Parteien abgelehnt!")


# Keine Partei gewählt

ballot = create_invalid_ballot([0, 0, 0, 0])

assert not verify(ballot)

print("Keine gewählte Partei abgelehnt!")

print("\nAlle erweiterten Sicherheitstests bestanden!")
