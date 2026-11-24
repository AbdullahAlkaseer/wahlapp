import json

from pathlib import Path
from Crypto.PublicKey import ElGamal
from Crypto.Random import get_random_bytes
from Crypto.Protocol.KDF import scrypt
from Crypto.Cipher import AES
from google.cloud import firestore


class ElectionCryptoService:

    def __init__(self, db=None):
        self.db = db


    
    def generate_keys(self):

        key = ElGamal.generate(
            2048,
            get_random_bytes,
        )

        p = int(key.p)
        q = (p - 1) // 2

        public_key = {
            "p": str(p),
            "q": str(q),
            "g": str(int(key.g)),
            "y": str(int(key.y)),
        }

        private_key = {
            "x": str(int(key.x)),
        }

        return public_key, private_key


    
    def _public_key_ref(self, election_id):

        return (
            self.db
            .collection("elections")
            .document(election_id)
            .collection("crypto")
            .document("public_key")
        )


   
    def save_public_key(self, election_id, public_key):

        self._public_key_ref(election_id).create({
            "p": public_key["p"],
            "q": public_key["q"],
            "g": public_key["g"],
            "y": public_key["y"],
            "algorithm": "ElGamal",
            "keySize": 2048,
            "schemaVersion": 1,
            "createdAt": firestore.SERVER_TIMESTAMP,
        })


    
    def get_public_key(self, election_id):

        document = self._public_key_ref(
            election_id
        ).get()

        if not document.exists:
            return None

        return document.to_dict()


    
    def save_private_key(
        self,
        election_id,
        private_key,
        password,
    ):

        if not password:
            raise ValueError("Passwort fehlt.")

        if not election_id.isascii() or not election_id.replace(
            "_", ""
        ).replace("-", "").isalnum():
            raise ValueError("Ungültige Wahl-ID.")

        directory = (
            Path(__file__).resolve().parent.parent
            / "private_keys"
        )

        directory.mkdir(
            parents=True,
            exist_ok=True,
        )

        path = directory / f"{election_id}.json"

        salt = get_random_bytes(16)

        key = scrypt(
            password.encode("utf-8"),
            salt,
            32,
            N=2**17,
            r=8,
            p=1,
        )

        cipher = AES.new(
            key,
            AES.MODE_GCM,
        )

        ciphertext, tag = cipher.encrypt_and_digest(
            json.dumps(private_key).encode("utf-8")
        )

        encrypted_data = {
            "salt": salt.hex(),
            "nonce": cipher.nonce.hex(),
            "tag": tag.hex(),
            "ciphertext": ciphertext.hex(),
        }

        with path.open("x", encoding="utf-8") as file:

            json.dump(
                encrypted_data,
                file,
                indent=4,
            )

        return path


   
    def load_private_key(
        self,
        election_id,
        password,
    ):
        

        if not election_id.isascii() or not election_id.replace(
            "_", ""
        ).replace("-", "").isalnum():
            raise ValueError("Ungültige Wahl-ID.")

        path = (
            Path(__file__).resolve().parent.parent
            / "private_keys"
            / f"{election_id}.json"
        )

        with path.open("r", encoding="utf-8") as file:

            data = json.load(file)

        key = scrypt(
            password.encode("utf-8"),
            bytes.fromhex(data["salt"]),
            32,
            N=2**17,
            r=8,
            p=1,
        )

        cipher = AES.new(
            key,
            AES.MODE_GCM,
            nonce=bytes.fromhex(data["nonce"]),
        )

        plaintext = cipher.decrypt_and_verify(
            bytes.fromhex(data["ciphertext"]),
            bytes.fromhex(data["tag"]),
        )

        return json.loads(
            plaintext.decode("utf-8")
        )
            

    def decrypt_test_vote(
        self, alpha, beta, public_key, private_key
    ):
        p = int(public_key["p"])
        q = int(public_key["q"])
        g = int(public_key["g"])
        y = int(public_key["y"])
        x = int(private_key["x"])

        alpha = int(alpha)
        beta = int(beta)

        if pow(g, x, p) != y:
            raise ValueError("Schlüsselpaar stimmt nicht überein.")

        for value in (alpha, beta):
            if not 0 < value < p:
                raise ValueError("Ungültiger verschlüsselter Wert.")

            if pow(value, q, p) != 1:
                raise ValueError("Ungültiges Gruppenelement.")

        shared_secret = pow(alpha, x, p)

        decrypted = (
            beta * pow(shared_secret, -1, p)
        ) % p

        if decrypted == 1:
            return 0

        if decrypted == g:
            return 1

        raise ValueError("Ungültige entschlüsselte Stimme.")