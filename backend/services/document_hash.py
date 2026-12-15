"""Ein Ausweis wählt nur einmal (WA-08).

Aus der Ausweisnummer wird mit einem geheimen Wert ein Code (HMAC-SHA256)
berechnet. Gespeichert wird nur dieser Code, nie die Ausweisnummer.

Der geheime Wert steht in der Umgebungsvariable ID_HASH_SECRET oder in
backend/.env. Er darf während einer Wahl nicht geändert werden, sonst
werden bereits benutzte Ausweise nicht mehr erkannt.
"""
import hashlib
import hmac
import os


SECRET_NAME = "ID_HASH_SECRET"
MIN_SECRET_LENGTH = 32


def load_id_hash_secret(env_path, environ=None):
    environ = os.environ if environ is None else environ
    secret = environ.get(SECRET_NAME, "").strip()

    if not secret and os.path.isfile(env_path):
        with open(env_path, encoding="utf-8-sig") as env_file:
            for line in env_file:
                name, separator, value = line.partition("=")
                if separator and name.strip() == SECRET_NAME:
                    secret = value.strip().strip("\"'")

    if len(secret) < MIN_SECRET_LENGTH:
        raise RuntimeError(
            f"{SECRET_NAME} fehlt oder ist zu kurz. Bitte in backend/.env "
            f"eintragen: {SECRET_NAME}=<zufälliger Wert>. Wert erzeugen mit: "
            'python -c "import secrets; print(secrets.token_hex(32))"'
        )

    return secret.encode("utf-8")


def document_hash(secret, election_id, document_number):
    # Deutsche Ausweisnummern enthalten kein "O", nur die Ziffer 0.
    number = document_number.strip().upper().replace("O", "0")
    message = f"{election_id}:{number}".encode("utf-8")
    return hmac.new(secret, message, hashlib.sha256).hexdigest()
