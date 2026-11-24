from getpass import getpass
from uuid import uuid4

from services.election_crypto_service import (
    ElectionCryptoService,
)


crypto = ElectionCryptoService()

public_key, private_key = crypto.generate_keys()

password = getpass("Testpasswort eingeben: ")

election_id = f"test_{uuid4().hex}"

path = crypto.save_private_key(
    election_id,
    private_key,
    password,
)

try:
    loaded_key = crypto.load_private_key(
        election_id,
        password,
    )

    assert private_key == loaded_key

    print("Speicherung erfolgreich!")
    print("Entschlüsselung erfolgreich!")
    print("Schlüssel stimmen überein: True")

    try:
        crypto.load_private_key(
            election_id,
            password + "_wrong",
        )
    except ValueError:
        print("Falsches Passwort abgelehnt!")
    else:
        raise AssertionError(
            "Falsches Passwort wurde akzeptiert!"
        )

finally:
    path.unlink()