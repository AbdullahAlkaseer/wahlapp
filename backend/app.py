from flask import Flask, request, jsonify
from flask_cors import CORS

from PIL import Image, ImageOps, ImageEnhance

import pytesseract
import io
import re
import os
import requests
import hashlib
import secrets
import time
import math
import unicodedata
from threading import RLock
from collections import Counter
from datetime import date
from threading import Lock

import cv2
import numpy as np
# WahlApp v13 experimental passive PAD
from anti_spoofing import check_live, PadUnavailable, PadQualityError

import firebase_admin

from firebase_admin import credentials
from firebase_admin import auth
from firebase_admin import firestore

from services.comparison_pdf import create_comparison_pdf_blueprint
from services.comparison_sources import create_comparison_sources_blueprint
from services.document_hash import document_hash, load_id_hash_secret
from services.wahlkreis_service import WahlkreisService
from services.candidate_service import CandidateService
from services.party_list_service import PartyListService
from services.results_service import ResultsService
from services.vote_validation_service import VoteValidationService
from services.vote_submission_service import (
    VoteSubmissionService,
    AlreadyVotedError,
    UserNotAllowedError,
)


# ============================================================
# FLASK
# ============================================================

app = Flask(__name__)

CORS(app)
app.register_blueprint(create_comparison_pdf_blueprint())
app.register_blueprint(create_comparison_sources_blueprint())


# ============================================================
# TESSERACT
# ============================================================

pytesseract.pytesseract.tesseract_cmd = (
    r"C:\Program Files\Tesseract-OCR\tesseract.exe"
)


# ============================================================
# BASIS-PFAD
# ============================================================

BASE_DIR = os.path.dirname(
    os.path.abspath(__file__)
)


# ============================================================
# WAHLKREIS-DATEN
# ============================================================

WAHLKREIS_FILE = os.path.join(
    BASE_DIR,
    "data",
    "elections",
    "btw_2025",
    "constituencies",
    "btw25_geometrie_wahlkreise_vg250_shp_geo.shp",
)

wahlkreis_service = WahlkreisService(
    WAHLKREIS_FILE
)


# ============================================================
# KANDIDATEN
# ============================================================

# Bundestagswahl 2025:
# Die Kandidaten werden über abgeordnetenwatch geladen.
#
# Bei einer zukünftigen Bundestagswahl muss später nur
# das Wahldatum geändert bzw. aus einer Konfiguration
# geladen werden.

candidate_service = CandidateService(
    election_date="2025-02-23"
)


# ============================================================
# LANDESLISTEN / ZWEITSTIMME
# ============================================================

ELECTIONS_DIR = os.path.join(
    BASE_DIR,
    "data",
    "elections",
)

party_list_service = PartyListService(
    ELECTIONS_DIR
)


# ============================================================
# STIMMZETTEL-VALIDIERUNG
# ============================================================

vote_validation_service = VoteValidationService(
    wahlkreis_service=wahlkreis_service,
    candidate_service=candidate_service,
    party_list_service=party_list_service,
    supported_election_id="btw_2025",
)



# ============================================================
# FIREBASE ADMIN
# ============================================================

SERVICE_ACCOUNT_PATH = os.path.join(
    BASE_DIR,
    "serviceAccountKey.json",
)

firebase_credential = credentials.Certificate(
    SERVICE_ACCOUNT_PATH
)

firebase_admin.initialize_app(
    firebase_credential
)

db = firestore.client()


# Geheimer Wert für den Ausweis-Code. Ohne ihn startet der Server nicht.
ID_HASH_SECRET = load_id_hash_secret(
    os.path.join(BASE_DIR, ".env")
)


# ============================================================
# STIMMEN SPEICHERN
# ============================================================

vote_submission_service = VoteSubmissionService(
    db=db,
    vote_validation_service=vote_validation_service,
)


# ============================================================
# WAHLERGEBNISSE
# ============================================================

results_service = ResultsService(
    db=db
)


# ============================================================
# FACE-MODELLE
# ============================================================

FACE_DETECTION_MODEL = os.path.join(
    BASE_DIR,
    "models",
    "face_detection_yunet_2023mar.onnx",
)

FACE_RECOGNITION_MODEL = os.path.join(
    BASE_DIR,
    "models",
    "face_recognition_sface_2021dec.onnx",
)


face_detector = cv2.FaceDetectorYN.create(
    FACE_DETECTION_MODEL,
    "",
    (320, 320),
    score_threshold=0.8,
    nms_threshold=0.3,
    top_k=5000,
)


face_recognizer = cv2.FaceRecognizerSF.create(
    FACE_RECOGNITION_MODEL,
    "",
)


# ============================================================
# VERIFICATION STATUS
# ============================================================

# Für unseren lokalen Prototyp.
#
# Beispiel:
#
# {
#     "firebaseUid": {
#         "ocr": True,
#         "face": True,
#         "liveness": False
#     }
# }

verification_sessions = {}
# Single-process prototype: permissions live only on the trusted server.
# A restart deliberately invalidates all voting permissions.
VOTING_SECONDS = 20 * 60
IDENTITY_SECONDS = 5 * 60
LIVENESS_SECONDS = 120
LIVENESS_MAX_FRAMES = 100
LIVENESS_MIN_INTERVAL = 0.45
LIVENESS_RETRIES = 3
FACE_MATCH_THRESHOLD = 0.363
voting_grants = {}
_voting_lock = RLock()


def _active_voting_grant(uid, election_id="btw_2025"):
    with _voting_lock:
        grant = voting_grants.get(uid)
        if grant is None:
            return None
        if time.monotonic() >= grant["deadline"]:
            voting_grants.pop(uid, None)
            return None
        if grant["area"]["electionId"] != election_id:
            return None
        return grant


def _remaining_seconds(grant):
    return max(0, math.ceil(grant["deadline"] - time.monotonic()))


def _require_voting_grant(uid, election_id):
    grant = _active_voting_grant(uid, election_id)
    if grant is None:
        raise UserNotAllowedError(
            "Ihre Wahlfreigabe fehlt oder ist abgelaufen. Bitte identifizieren Sie sich erneut."
        )
    return grant


def _check_requested_area(data, area):
    # Never allow a client to substitute its own constituency or state.
    if str(data.get("wahlkreis")) != str(area["wahlkreisNummer"]) or data.get("bundesland") != area["bundesland"]:
        raise ValueError("Die Auswahl gehört nicht zu Ihrem ermittelten Wahlkreis oder Bundesland.")


def _reset_identity_attempt(uid):
    with _voting_lock:
        voting_grants.pop(uid, None)
        verification_sessions.pop(uid, None)
        # Purge expired attempts (including transient biometric features).
        now = time.monotonic()
        for key, value in list(verification_sessions.items()):
            if now >= value.get("identityDeadline", 0):
                verification_sessions.pop(key, None)
        return get_verification_session(uid)


def _address_key(value):
    return "".join(c for c in unicodedata.normalize("NFKC", str(value or "")).casefold() if c.isalnum())


def _street_key(value):
    # The OCR regex captures STR but excludes the optional trailing dot.
    # Expand only this conventional suffix, never guess other letters.
    raw = unicodedata.normalize("NFKC", str(value or "")).strip()
    raw = re.sub(r"str\.?$", "strasse", raw, flags=re.IGNORECASE)
    return _address_key(raw)



def get_verification_session(uid):

    if uid not in verification_sessions:

        verification_sessions[uid] = {
            "identityDeadline": time.monotonic() + IDENTITY_SECONDS,
            "ocr": False,
            "face": False,
            "liveness": False,
            # Die vollständige Anschrift existiert nur kurzzeitig
            # im Arbeitsspeicher während der Ausweisprüfung.
            "verifiedAddressCandidate": None,
            # Nach Bestätigung wird nur die abgeleitete
            # Wahlkreiszuordnung weitergeführt.
            "electoralAreaCandidate": None,
            "addressConfirmed": False,
        }

    return verification_sessions[uid]


# ============================================================
# FIREBASE TOKEN PRÜFEN
# ============================================================

def get_authenticated_user():

    authorization = request.headers.get(
        "Authorization", ""
    )

    if not authorization:
        print("AUTH FEHLER: Authorization-Header fehlt")
        return None

    if not authorization.startswith("Bearer "):
        print("AUTH FEHLER: Ungültiger Authorization-Header")
        return None

    token = authorization[len("Bearer "):].strip()

    if not token:
        print("AUTH FEHLER: Firebase-Token ist leer")
        return None

    try:
        decoded_token = auth.verify_id_token(token)
        print("AUTH OK: Firebase-Token erfolgreich geprüft")
        return decoded_token

    except Exception as e:
        print(
            "AUTH FEHLER:",
            type(e).__name__,
            str(e),
        )
        return None
# ============================================================
# OCR-DATEN AUSLESEN
# ============================================================

def _clean_ocr_lines(text):
    return [
        re.sub(r"\s+", " ", line).strip()
        for line in text.splitlines()
        if line.strip()
    ]


def _clean_name(value):
    if value is None:
        return None

    value = value.upper()
    value = value.replace("«", "<").replace("‹", "<")
    value = re.sub(r"[^A-ZÄÖÜß<\-\s]", "", value)
    value = value.replace("<", " ")
    value = re.sub(r"\s+", " ", value).strip(" -")

    if len(value) < 2:
        return None

    return value


def _name_common_suffix(first, second):
    """
    OCR kann am Anfang eines Namens einzelne Störzeichen ergänzen,
    z. B. LALKASEER oder BIALKASEER statt ALKASEER.
    Wenn zwei unabhängig gelesene Werte fast vollständig denselben
    langen Wort-Endteil besitzen, verwenden wir diesen nur als
    Gegenprüfung. Bei zu großer Abweichung wird nichts geraten.
    """
    first = _clean_name(first)
    second = _clean_name(second)

    if not first or not second:
        return None

    if first == second:
        return first

    # Bei mehreren Namen nur den ersten Block für den Nachnamenvergleich.
    a = first.replace(" ", "")
    b = second.replace(" ", "")

    suffix_chars = []

    for ca, cb in zip(reversed(a), reversed(b)):
        if ca != cb:
            break
        suffix_chars.append(ca)

    suffix = "".join(reversed(suffix_chars))

    extra_a = len(a) - len(suffix)
    extra_b = len(b) - len(suffix)

    # Nur kleine OCR-Störungen am Anfang zulassen.
    if (
        len(suffix) >= 5
        and extra_a <= 3
        and extra_b <= 3
    ):
        return suffix

    return None


def _extract_mrz_names(text):
    """
    Liest Namen ausschließlich aus MRZ-ähnlichen Zeilen.
    Mehrere OCR-Treffer werden gesammelt; es wird nicht mehr
    einfach der längste Treffer gewählt.
    """
    candidates = []

    for raw_line in text.splitlines():
        line = raw_line.upper()
        line = line.replace("«", "<").replace("‹", "<")
        line = re.sub(r"\s+", "", line)

        # Typische Namenszeile:
        # ALKASEER<<ABDULLAH<<<<<<<<<<<<
        match = re.search(
            r"([A-ZÄÖÜ]{2,})<<"
            r"([A-ZÄÖÜ]{2,}(?:<[A-ZÄÖÜ]{2,})*)",
            line,
        )

        if not match:
            continue

        surname = _clean_name(
            match.group(1)
        )

        # Einzelnes < trennt mehrere Vornamen,
        # << und mehr sind Füllzeichen und werden nicht übernommen.
        forename_raw = match.group(2)
        forename = _clean_name(
            forename_raw.replace("<", " ")
        )

        if not surname or not forename:
            continue

        if surname in {
            "IDD",
            "D",
            "DEU",
            "PERSONALAUSWEIS",
        }:
            continue

        candidates.append(
            (surname, forename)
        )

    if not candidates:
        return None, None

    # Exakte Mehrheitsentscheidung.
    from collections import Counter

    counts = Counter(candidates)
    ranked = counts.most_common()

    if len(ranked) == 1:
        return ranked[0][0]

    best_pair, best_count = ranked[0]
    second_count = ranked[1][1]

    if best_count > second_count:
        return best_pair

    # Bei Gleichstand nicht nach "längster Name" raten.
    # Nur offensichtliche einzelne OCR-Präfix-Störungen zusammenführen.
    surnames = [pair[0] for pair, _ in ranked]
    forenames = [pair[1] for pair, _ in ranked]

    common_surname = surnames[0]

    for candidate in surnames[1:]:
        common_surname = _name_common_suffix(
            common_surname,
            candidate,
        )

        if common_surname is None:
            break

    # Vornamen müssen bei einem Gleichstand exakt übereinstimmen.
    normalized_forenames = {
        _clean_name(value)
        for value in forenames
        if _clean_name(value)
    }

    if (
        common_surname
        and len(normalized_forenames) == 1
    ):
        return (
            common_surname,
            next(iter(normalized_forenames)),
        )

    # Unsicher -> lieber nicht verifizieren als falschen Namen akzeptieren.
    return None, None

def _extract_label_name(lines, label_pattern, skip_pattern=None):
    for index, line in enumerate(lines):
        if not re.search(
            label_pattern,
            line,
            re.IGNORECASE,
        ):
            continue

        for candidate in lines[index + 1:index + 6]:
            upper_candidate = candidate.upper()

            if skip_pattern and re.search(
                skip_pattern,
                upper_candidate,
                re.IGNORECASE,
            ):
                continue

            if re.search(
                r"GEBURT|DATE OF BIRTH|"
                r"STAATSANGEH|NATIONAL|"
                r"GÜLTIG|EXPIRY|"
                r"ANSCHRIFT|ADDRESS|"
                r"GESCHLECHT|SEX|"
                r"ART DES TITELS|TYPE OF PERMIT|"
                r"NAME/SURNAME|VORNAMEN/GIVEN",
                upper_candidate,
                re.IGNORECASE,
            ):
                continue

            cleaned = _clean_name(candidate)

            if (
                cleaned
                and 2 <= len(cleaned) <= 45
                and not re.search(r"\d", candidate)
            ):
                return cleaned

    return None


def _extract_birth_date(text):
    lines = _clean_ocr_lines(text)

    date_pattern = re.compile(
        r"\b(\d{2})[\s.\-/](\d{2})[\s.\-/](\d{4})\b"
    )

    # Zuerst gezielt am Geburtsdatum-Feld suchen.
    for index, line in enumerate(lines):
        if not re.search(
            r"GEBURTSDATUM|GEBURTSTAG|DATE OF BIRTH|DATE DE NAISSANCE",
            line,
            re.IGNORECASE,
        ):
            continue

        nearby = " ".join(
            lines[index:index + 5]
        )

        match = date_pattern.search(nearby)

        if match:
            day, month, year = match.groups()
            return f"{day}.{month}.{year}"

    # Fallback: erste plausible vierstellige Datumsangabe.
    for line in lines:
        match = date_pattern.search(line)

        if not match:
            continue

        day, month, year = match.groups()

        try:
            year_number = int(year)

            if 1900 <= year_number <= 2100:
                return f"{day}.{month}.{year}"

        except ValueError:
            pass

    # MRZ-Fallback: YYMMDD + Prüfziffer + Geschlecht.
    for raw_line in text.splitlines():
        compact = re.sub(
            r"\s+",
            "",
            raw_line.upper(),
        )

        match = re.search(
            r"(?<!\d)(\d{6})\d[<MFX]",
            compact,
        )

        if not match:
            continue

        value = match.group(1)

        try:
            yy = int(value[0:2])
            mm = int(value[2:4])
            dd = int(value[4:6])

            # Für den aktuellen Uni-Prototyp: 00-26 -> 20xx, sonst 19xx.
            year = 2000 + yy if yy <= 26 else 1900 + yy

            if (
                1 <= mm <= 12
                and 1 <= dd <= 31
            ):
                return f"{dd:02d}.{mm:02d}.{year:04d}"

        except ValueError:
            pass

    return None


def is_german_personalausweis(text):
    """
    Für die Wahlverifikation akzeptiert der Prototyp bewusst
    nur einen deutschen Personalausweis.

    Aufenthaltstitel/Residence Permits werden ausdrücklich
    nicht als deutscher Personalausweis akzeptiert.
    """
    upper_text = text.upper()

    compact = re.sub(
        r"[^A-ZÄÖÜ0-9<]",
        "",
        upper_text,
    )

    if (
        "AUFENTHALTSTITEL" in compact
        or "RESIDENCEPERMIT" in compact
        or "AUFENTHALTSERLAUBNIS" in compact
    ):
        return False

    score = 0

    if "PERSONALAUSWEIS" in compact:
        score += 4

    if "BUNDESREPUBLIK" in compact:
        score += 2

    if (
        "DEUTSCHLAND" in compact
        or "DEUTSCH" in compact
    ):
        score += 2

    if (
        "NAME/SURNAME" in upper_text
        or "VORNAMEN/GIVEN" in upper_text
        or "GEBURTSNAME" in upper_text
    ):
        score += 1

    compact_with_angles = re.sub(
        r"\s+",
        "",
        upper_text,
    )

    if re.search(
        r"\bIDD",
        compact_with_angles,
    ):
        score += 4

    german_signal = (
        "DEUTSCH" in upper_text
        or "DEUTSCHLAND" in upper_text
        or re.search(
            r"\bDEU\b",
            upper_text,
        ) is not None
        or re.search(
            r"\bIDD",
            compact_with_angles,
        ) is not None
    )

    return score >= 3 and german_signal


def run_identity_ocr(image):
    """
    Mehrere OCR-Varianten auf der Vorderseite ausführen.
    Bei einer Collage (Vorderseite oben, Rückseite unten)
    wird für Personendaten nur die obere Hälfte ausgewertet.
    """
    from PIL import ImageOps, ImageEnhance

    image = ImageOps.exif_transpose(
        image
    ).convert("RGB")

    width, height = image.size

    if height > width * 1.15:
        front = image.crop(
            (
                0,
                0,
                width,
                int(height * 0.54),
            )
        )
    else:
        front = image

    scale = max(
        2,
        min(
            4,
            int(
                2200
                / max(front.width, 1)
            ),
        ),
    )

    enlarged = front.resize(
        (
            front.width * scale,
            front.height * scale,
        )
    )

    gray = ImageOps.grayscale(
        enlarged
    )

    contrast = ImageOps.autocontrast(
        gray
    )

    sharp = ImageEnhance.Sharpness(
        contrast
    ).enhance(2.0)

    threshold = contrast.point(
        lambda p: 255 if p > 155 else 0
    )

    jobs = [
        (enlarged, 3),
        (contrast, 6),
        (sharp, 11),
        (threshold, 11),
    ]

    texts = []

    for variant, psm in jobs:
        candidate_text = (
            pytesseract.image_to_string(
                variant,
                lang="deu",
                config=f"--psm {psm}",
            )
        )

        if (
            candidate_text
            and candidate_text.strip()
            and candidate_text not in texts
        ):
            texts.append(
                candidate_text
            )

    return texts


def run_mrz_ocr(image):
    """
    Liest gezielt die MRZ auf der Rückseite.
    Das verbessert Name/Vorname deutlich, wenn die sichtbare
    Beschriftung durch Sicherheitsmuster gestört wird.
    """
    from PIL import ImageOps

    image = ImageOps.exif_transpose(
        image
    ).convert("RGB")

    width, height = image.size

    # Bei einer Collage: Rückseite ist unten.
    if height > width * 1.15:
        back = image.crop(
            (
                0,
                int(height * 0.47),
                width,
                height,
            )
        )
    else:
        back = image

    # MRZ liegt beim deutschen Personalausweis unten.
    mrz_region = back.crop(
        (
            0,
            int(back.height * 0.60),
            back.width,
            back.height,
        )
    )

    scale = max(
        2,
        min(
            5,
            int(
                2600
                / max(
                    mrz_region.width,
                    1,
                )
            ),
        ),
    )

    enlarged = mrz_region.resize(
        (
            mrz_region.width * scale,
            mrz_region.height * scale,
        )
    )

    gray = ImageOps.autocontrast(
        ImageOps.grayscale(
            enlarged
        )
    )

    texts = []

    for psm in (6, 11):
        candidate_text = (
            pytesseract.image_to_string(
                gray,
                lang="deu",
                config=f"--psm {psm}",
            )
        )

        if (
            candidate_text
            and candidate_text.strip()
            and candidate_text not in texts
        ):
            texts.append(
                candidate_text
            )

    return texts


def extract_identity_data(text):
    """
    Extrahiert Personendaten aus einem deutschen Personalausweis.

    Sicherheitsprinzip:
    - Name/Vorname bevorzugt aus der MRZ.
    - Sichtbare Beschriftung dient als Gegenprüfung.
    - Bei kleinen OCR-Präfixfehlern kann ein langer gemeinsamer
      Namens-Endteil bestätigt werden.
    - Bei echter Mehrdeutigkeit wird kein Name geraten.
    """
    lines = _clean_ocr_lines(text)

    mrz_surname, mrz_forename = (
        _extract_mrz_names(
            text
        )
    )

    label_surname = _extract_label_name(
        lines,
        r"(?:\[A\]\s*)?NAME\s*/\s*SURNAME|"
        r"\bNAME\b.*\bSURNAME\b",
        skip_pattern=(
            r"GEBURTSNAME|NAME AT BIRTH|"
            r"NOM DE NAISSANCE"
        ),
    )

    label_forename = _extract_label_name(
        lines,
        r"VORNAMEN|GIVEN NAMES|PRENOMS|PRÉNOMS",
    )

    # Nachname:
    # MRZ ist die primäre Quelle. Die sichtbare Zeile wird nur
    # genutzt, um typische vorangestellte OCR-Störzeichen zu korrigieren.
    surname = mrz_surname

    if (
        mrz_surname
        and label_surname
    ):
        if mrz_surname == label_surname:
            surname = mrz_surname
        else:
            reconciled = _name_common_suffix(
                mrz_surname,
                label_surname,
            )

            if reconciled:
                surname = reconciled

    elif (
        not mrz_surname
        and label_surname
    ):
        # Nur als Fallback. Die gesamte Dokumentprüfung bleibt
        # weiterhin vom deutschen Personalausweis-Signal abhängig.
        surname = label_surname

    # Vorname:
    forename = mrz_forename

    if (
        mrz_forename
        and label_forename
    ):
        mrz_clean = _clean_name(
            mrz_forename
        )
        label_clean = _clean_name(
            label_forename
        )

        if (
            mrz_clean
            and label_clean
            and (
                mrz_clean == label_clean
                or mrz_clean.startswith(
                    label_clean
                )
            )
        ):
            forename = label_clean

    elif (
        not mrz_forename
        and label_forename
    ):
        forename = label_forename

    date_of_birth = _extract_birth_date(
        text
    )

    nationality = None

    if is_german_personalausweis(text):
        nationality = "DEU"

    return {
        "surname": surname,
        "forename": forename,
        "dateOfBirth": date_of_birth,
        "nationality": nationality,
    }

def extract_address_data(text):
    """
    Erkennt die Anschrift aus dem OCR-Text.
    """
    lines = _clean_ocr_lines(text)

    address = {
        "strasse": None,
        "hausnummer": None,
        "plz": None,
        "ort": None,
    }

    label_pattern = re.compile(
        r"\b(?:ANSCHRIFT|ADDRESS|ADRESSE)\b",
        re.IGNORECASE,
    )

    postal_pattern = re.compile(
        r"\b(?P<plz>\d{5})"
        r"[\s,.;:'\"„“‚`-]+"
        r"(?P<ort>[A-Za-zÄÖÜäöüß][A-Za-zÄÖÜäöüß\-\s]{1,35})",
        re.IGNORECASE,
    )

    street_pattern = re.compile(
        r"(?P<strasse>"
        r"[A-Za-zÄÖÜäöüß][A-Za-zÄÖÜäöüß\-\s]{1,35}?"
        r"(?:STRASSE|STRAßE|STR|WEG|PLATZ|ALLEE|"
        r"GASSE|RING|DAMM|UFER|STEIG)"
        r")"
        r"[\s.,:;)\]>'\"-]*"
        r"(?P<hausnummer>\d{1,4}[a-zA-Z]?"
        r"(?:\s*[-/]\s*\d{1,4}[a-zA-Z]?)?)",
        re.IGNORECASE,
    )

    forbidden_pattern = re.compile(
        r"ANSCHRIFT|ADDRESS|ADRESSE|"
        r"AUSSTELLUNGSDATUM|BEHÖRDE|AUTHORITY|"
        r"GEBURTSORT|PLACE OF BIRTH|"
        r"WILLY.BRANDT|STADT\s+BOCHUM",
        re.IGNORECASE,
    )

    label_indexes = [
        index
        for index, line in enumerate(lines)
        if label_pattern.search(line)
    ]

    search_groups = []

    for index in label_indexes:
        same_line = re.sub(
            label_pattern,
            "",
            lines[index],
        ).strip(" /:;,-")

        search_groups.append(
            [same_line]
            + lines[index + 1:index + 10]
        )

    if not search_groups:
        search_groups = [lines]

    for group in search_groups:
        for entry in group:
            if not entry:
                continue

            postal_match = (
                postal_pattern.search(
                    entry
                )
            )

            if (
                postal_match
                and address["plz"] is None
            ):
                address["plz"] = (
                    postal_match.group(
                        "plz"
                    )
                )

                address["ort"] = (
                    postal_match.group(
                        "ort"
                    )
                    .strip(" ,.;:-")
                    .upper()
                )

            street_entries = [
                entry,
                re.sub(
                    r"(?<=[A-Za-zÄÖÜäöüß])\s+(?=[A-Za-zÄÖÜäöüß])",
                    "",
                    entry,
                ),
            ]

            for street_entry in street_entries:
                street_match = (
                    street_pattern.search(
                        street_entry
                    )
                )

                if not street_match:
                    continue

                street_name = (
                    street_match.group(
                        "strasse"
                    )
                    .strip(" ,.;:-")
                )

                house_number = (
                    street_match.group(
                        "hausnummer"
                    )
                    .strip()
                )

                if forbidden_pattern.search(
                    street_name
                ):
                    continue

                address["strasse"] = (
                    street_name.upper()
                )

                address["hausnummer"] = (
                    house_number
                )

                break

            if all(address.values()):
                return address

    return address


def extract_address_from_image(image):
    """
    OCR für die Rückseite. Bei einer Collage liegt die Rückseite
    unten. Ein zusätzlicher Crop konzentriert sich auf den
    oberen Adressbereich der Rückseite.
    """
    from PIL import ImageOps, ImageEnhance
    from collections import Counter

    image = ImageOps.exif_transpose(
        image
    ).convert("RGB")

    width, height = image.size

    if height > width * 1.15:
        back = image.crop(
            (
                0,
                int(height * 0.46),
                width,
                height,
            )
        )
    else:
        back = image

    regions = [
        back,
        back.crop(
            (
                0,
                0,
                back.width,
                int(
                    back.height * 0.58
                ),
            )
        ),
    ]

    results = []

    for region_number, region in enumerate(regions):
        scale = max(
            2,
            min(
                5,
                int(
                    3000
                    / max(
                        region.width,
                        1,
                    )
                ),
            ),
        )

        enlarged = region.resize(
            (
                region.width * scale,
                region.height * scale,
            )
        )

        gray = ImageOps.grayscale(
            enlarged
        )

        contrast = ImageOps.autocontrast(
            gray
        )

        sharp = ImageEnhance.Sharpness(
            contrast
        ).enhance(2.0)

        jobs = [
            (contrast, 6),
            (sharp, 11),
        ]

        for variant, psm in jobs:
            candidate_text = (
                pytesseract.image_to_string(
                    variant,
                    lang="deu",
                    config=f"--psm {psm}",
                )
            )

            candidate = (
                extract_address_data(
                    candidate_text
                )
            )

            print(
                "OCR ADRESS-VARIANTE:",
                region_number,
                "PSM:",
                psm,
                candidate,
            )

            if any(
                candidate.values()
            ):
                results.append(
                    candidate
                )

    result_address = {
        "strasse": None,
        "hausnummer": None,
        "plz": None,
        "ort": None,
    }

    if not results:
        return result_address

    postal_candidates = Counter(
        (
            item["plz"],
            item["ort"],
        )
        for item in results
        if item["plz"]
        and item["ort"]
    )

    if postal_candidates:
        (
            plz,
            ort,
        ), _ = (
            postal_candidates
            .most_common(1)[0]
        )

        result_address["plz"] = (
            plz
        )

        result_address["ort"] = (
            ort
        )

    street_candidates = Counter(
        (
            item["strasse"],
            item["hausnummer"],
        )
        for item in results
        if item["strasse"]
        and item["hausnummer"]
    )

    if street_candidates:
        (
            street_name,
            number,
        ), _ = (
            street_candidates
            .most_common(1)[0]
        )

        result_address["strasse"] = (
            street_name
        )

        result_address["hausnummer"] = (
            number
        )

    print(
        "ENDGÜLTIGE OCR-ADRESSE:",
        result_address,
    )

    return result_address


def check_required_identity_data(
    identity_data,
):
    return (
        identity_data["surname"]
        is not None
        and identity_data["forename"]
        is not None
        and identity_data["dateOfBirth"]
        is not None
        and identity_data["nationality"]
        == "DEU"
    )

# ============================================================
# BILD FÜR OPENCV LADEN
# ============================================================

def decode_image(image_bytes):

    image_array = np.frombuffer(
        image_bytes,
        dtype=np.uint8,
    )

    image = cv2.imdecode(
        image_array,
        cv2.IMREAD_COLOR,
    )

    if image is None:

        raise ValueError(
            "Das Bild konnte nicht gelesen werden."
        )

    return image


# ============================================================
# GESICHT ERKENNEN
# ============================================================

# YuNet uses a mutable input size. Keep setting the size and inference atomic.
_face_detector_lock = Lock()
_face_recognizer_lock = Lock()


def detect_face(image):
    height, width = image.shape[:2]

    # Preserve the original successful path. Only try smaller images if
    # the original has no detection at the existing 0.80 threshold.
    with _face_detector_lock:
        face_detector.setInputSize((width, height))
        _, faces = face_detector.detect(image)
        if faces is not None and len(faces) > 0:
            if len(faces) != 1:
                return None
            face = np.asarray(faces[0], dtype=np.float32)
            if face.shape != (15,) or not np.isfinite(face).all() or face[2] <= 0 or face[3] <= 0 or face[-1] < 0.8:
                return None
            return face

        # Bound the fallback work and never enlarge a smaller input.
        for edge in (640, 320, 960):
            if max(height, width) <= edge:
                continue
            scale = edge / max(height, width)
            scaled_width = max(1, round(width * scale))
            scaled_height = max(1, round(height * scale))
            scaled = cv2.resize(
                image, (scaled_width, scaled_height),
                interpolation=cv2.INTER_AREA,
            )
            face_detector.setInputSize((scaled_width, scaled_height))
            _, candidates = face_detector.detect(scaled)
            if candidates is None or len(candidates) == 0:
                continue
            if len(candidates) != 1:
                # Do not select between multiple faces in a fallback image.
                print("[FACE] Skalierungs-Fallback: mehrere Gesichter; abgelehnt", flush=True)
                return None

            # YuNet returns x, y, w, h, five (x, y) landmarks and score.
            # Map every coordinate back to the original image; alignCrop
            # and liveness both still receive original-image coordinates.
            face = np.asarray(candidates[0], dtype=np.float32).copy()
            if face.shape != (15,) or not np.isfinite(face).all():
                return None
            if face[2] <= 0 or face[3] <= 0 or face[-1] < 0.8:
                return None
            face[0:14:2] *= width / scaled_width
            face[1:14:2] *= height / scaled_height
            print(f"[FACE] Skalierungs-Fallback: {scaled_width}x{scaled_height}; Konfidenz={float(face[-1]):.3f}", flush=True)
            return face

    return None


# ============================================================
# FACE FEATURE
# ============================================================

def get_face_feature(image):

    face = detect_face(
        image
    )

    if face is None:
        return None

    with _face_recognizer_lock:
        aligned_face = (
            face_recognizer.alignCrop(
                image,
                face,
            )
        )

        feature = (
            face_recognizer.feature(
                aligned_face
            )
        )

    return feature


# ============================================================
# LIVENESS LANDMARKS
# ============================================================

def get_face_landmarks(image):

    face = detect_face(
        image
    )

    if face is None:
        return None

    x = float(
        face[0]
    )

    width = float(
        face[2]
    )

    right_eye_x = float(
        face[4]
    )

    left_eye_x = float(
        face[6]
    )

    nose_x = float(
        face[8]
    )

    if width <= 0:
        return None

    right_eye_relative = (
        right_eye_x - x
    ) / width

    left_eye_relative = (
        left_eye_x - x
    ) / width

    nose_relative = (
        nose_x - x
    ) / width

    return {
        "rightEyeX":
            right_eye_relative,

        "leftEyeX":
            left_eye_relative,

        "noseX":
            nose_relative,
    }


def calculate_head_direction(
    image,
):

    landmarks = (
        get_face_landmarks(
            image
        )
    )

    if landmarks is None:
        return None

    right_eye = landmarks[
        "rightEyeX"
    ]

    left_eye = landmarks[
        "leftEyeX"
    ]

    nose = landmarks[
        "noseX"
    ]

    eye_center = (
        right_eye
        + left_eye
    ) / 2.0

    direction_value = (
        nose - eye_center
    )

    return direction_value


# ============================================================
# START
# ============================================================

@app.route(
    "/",
    methods=["GET"],
)
def start():

    return jsonify({
        "status": "ok",
        "message":
            "OCR-, Face-, Liveness-, Wahlkreis-, Kandidaten- und Firebase-Backend läuft."
    })


# ============================================================
# WAHLKREIS ÜBER ADRESSE FINDEN
# ============================================================

def _resolve_electoral_area_from_address(address):
    """
    Verarbeitet eine bestätigte Anschrift nur temporär und gibt
    ausschließlich die abgeleitete Wahlkreiszuordnung zurück.

    Die vollständige Adresse wird von dieser Funktion nicht
    gespeichert.
    """
    strasse = str(address.get("strasse", "")).strip()
    hausnummer = str(address.get("hausnummer", "")).strip()
    plz = str(address.get("plz", "")).strip()
    ort = str(address.get("ort", "")).strip()

    if not all([strasse, hausnummer, plz, ort]):
        raise ValueError(
            "Die bestätigte Adresse ist unvollständig."
        )

    params = {
        "street": f"{hausnummer} {strasse}",
        "postalcode": plz,
        "city": ort,
        "country": "Germany",
        "format": "jsonv2",
        "limit": 1,
        "addressdetails": 1,
    }

    headers = {
        "User-Agent": "WahlApp-University-Project/1.0",
        "Accept-Language": "de",
    }

    response = requests.get(
        "https://nominatim.openstreetmap.org/search",
        params=params,
        headers=headers,
        timeout=10,
    )
    response.raise_for_status()

    results = response.json()
    if not results:
        raise LookupError(
            "Die bestätigte Adresse konnte keinem Ort zugeordnet werden."
        )

    match = results[0]
    details = match.get("address", {})
    road = details.get("road") or details.get("pedestrian") or details.get("residential") or details.get("footway")
    cities = [details.get(k) for k in ("city", "town", "village", "municipality", "hamlet", "city_district", "suburb")]
    street_matches = bool(road) and _street_key(road) == _street_key(strasse)
    print("[WAHLKREIS] Strassenabgleich:", street_matches,
          "OCR-Str-Abkuerzung:", bool(re.search(r"str\.?$", strasse, re.IGNORECASE)),
          "Kartendienst-Str-Abkuerzung:", bool(re.search(r"str\.?$", str(road or "").strip(), re.IGNORECASE)),
          flush=True)
    if (details.get("country_code", "").lower() != "de"
            or _address_key(details.get("postcode")) != _address_key(plz)
            or _address_key(details.get("house_number")) != _address_key(hausnummer)
            or not street_matches
            or _address_key(ort) not in {_address_key(c) for c in cities if c}):
        raise LookupError("Die erkannte Anschrift konnte nicht eindeutig einer Hausadresse zugeordnet werden. Bitte scannen Sie den Ausweis erneut.")
    latitude = float(match["lat"])
    longitude = float(match["lon"])

    wahlkreis = wahlkreis_service.find_wahlkreis(
        latitude,
        longitude,
    )

    if wahlkreis is None:
        raise LookupError(
            "Für die bestätigte Adresse konnte kein Bundestagswahlkreis gefunden werden."
        )

    return {
        "electionId": "btw_2025",
        "wahlkreisNummer": int(wahlkreis["nummer"]),
        "wahlkreisName": str(wahlkreis["name"]),
        "bundesland": str(wahlkreis["bundesland"]),
        "source": "german_id_ocr",
    }


@app.route(
    "/geocode",
    methods=["POST"],
)
def geocode():
    try:
        data = request.get_json()

        if not data:
            return jsonify({
                "success": False,
                "message": "Keine Adressdaten wurden übertragen.",
            }), 400

        area = _resolve_electoral_area_from_address(data)

        # Legacy-Endpunkt für bestehende Screens/Tests.
        # Die Adresse selbst wird auch hier nicht persistiert.
        return jsonify({
            "success": True,
            "wahlkreis": {
                "nummer": area["wahlkreisNummer"],
                "name": area["wahlkreisName"],
                "bundesland": area["bundesland"],
            },
        })

    except ValueError as error:
        return jsonify({
            "success": False,
            "message": str(error),
        }), 400

    except LookupError as error:
        return jsonify({
            "success": False,
            "message": str(error),
        }), 404

    except requests.RequestException as error:
        print("Geocoding Fehler:", error)
        return jsonify({
            "success": False,
            "message": "Der Adressdienst ist momentan nicht erreichbar.",
        }), 502

    except Exception as error:
        print("Wahlkreis Fehler:", error)
        return jsonify({
            "success": False,
            "message": "Bei der Wahlkreisermittlung ist ein Fehler aufgetreten.",
        }), 500


# ============================================================
# DIREKTKANDIDATEN
# ============================================================

@app.route(
    "/candidates/<int:wahlkreis_nummer>",
    methods=["GET"],
)
def get_candidates(
    wahlkreis_nummer,
):

    try:

        candidates = (
            candidate_service.get_candidates(
                wahlkreis_nummer
            )
        )


        return jsonify({
            "success": True,

            "wahlkreis":
                wahlkreis_nummer,

            "candidates":
                candidates,
        })


    except requests.RequestException as e:

        print(
            "Abgeordnetenwatch API Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Die Kandidatendaten konnten momentan nicht von der externen Datenquelle geladen werden.",
        }), 502


    except Exception as e:

        print(
            "Fehler beim Laden der Kandidaten:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Die Kandidaten konnten nicht geladen werden.",
        }), 500


# ============================================================
# LANDESLISTEN FÜR DIE ZWEITSTIMME
# ============================================================

@app.route(
    "/elections/<election_id>/party-lists",
    methods=["GET"],
)
def get_party_lists(
    election_id,
):

    try:

        bundesland = request.args.get(
            "bundesland",
            "",
        ).strip()

        if not bundesland:

            return jsonify({
                "success": False,
                "message":
                    "Das Bundesland fehlt.",
            }), 400

        result = (
            party_list_service
            .get_party_lists(
                election_id,
                bundesland,
            )
        )

        return jsonify({
            "success": True,
            **result,
        })

    except FileNotFoundError as e:

        print(
            "Wahldaten nicht gefunden:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Die Wahldaten wurden nicht gefunden.",
        }), 404

    except ValueError as e:

        print(
            "Ungültige Wahldaten:",
            e,
        )

        return jsonify({
            "success": False,
            "message": str(e),
        }), 400

    except Exception as e:

        print(
            "Landeslisten Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Die Landeslisten konnten "
                "nicht geladen werden.",
        }), 500



# ============================================================
# STIMMZETTEL PRÜFEN
# ============================================================

@app.route(
    "/elections/<election_id>/validate-vote",
    methods=["POST"],
)
def validate_vote(
    election_id,
):

    user = get_authenticated_user()
    if user is None:
        return jsonify(success=False, valid=False, message="Bitte melden Sie sich erneut an."), 401
    try:
        grant = _require_voting_grant(user["uid"], election_id)
        area = grant["area"]

        data = (
            request.get_json(
                silent=True
            )
            or {}
        )

        _check_requested_area(data, area)
        result = (
            vote_validation_service
            .validate_vote(
                election_id=election_id,
                wahlkreis_nummer=area["wahlkreisNummer"],
                bundesland=area["bundesland"],
                first_vote_candidacy_id=data.get(
                    "firstVoteCandidacyId"
                ),
                second_vote_party_id=data.get(
                    "secondVotePartyId"
                ),
            )
        )

        if _active_voting_grant(user["uid"], election_id) is not grant:
            raise UserNotAllowedError("Ihre Wahlfreigabe ist abgelaufen. Bitte identifizieren Sie sich erneut.")
        return jsonify({
            "success": True,
            **result,
        })

    except UserNotAllowedError as e:
        return jsonify(success=False, valid=False, code="VERIFICATION_REQUIRED", message=str(e)), 403

    except FileNotFoundError as e:

        print(
            "Wahldaten nicht gefunden:",
            e,
        )

        return jsonify({
            "success": False,
            "valid": False,
            "message":
                "Die Wahldaten wurden nicht gefunden.",
        }), 404

    except requests.RequestException as e:

        print(
            "Kandidatenquelle Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "valid": False,
            "message":
                "Die Kandidatendaten konnten momentan nicht geladen werden.",
        }), 502

    except (ValueError, TypeError) as e:

        return jsonify({
            "success": False,
            "valid": False,
            "message": str(e),
        }), 400

    except Exception as e:

        print(
            "Stimmzettel-Validierung Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "valid": False,
            "message":
                "Der Stimmzettel konnte nicht geprüft werden.",
        }), 500


# ============================================================
# STIMME SPEICHERN
# ============================================================

@app.route(
    "/elections/<election_id>/vote",
    methods=["POST"],
)
def submit_vote(
    election_id,
):

    user = get_authenticated_user()

    if user is None:

        return jsonify({
            "success": False,
            "saved": False,
            "message":
                "Sie sind nicht authentifiziert.",
        }), 401

    try:

        data = (
            request.get_json(
                silent=True
            )
            or {}
        )

        with _voting_lock:
            grant = _require_voting_grant(user["uid"], election_id)
            area = grant["area"]
            _check_requested_area(data, area)

            def authorization_check():
                if _active_voting_grant(user["uid"], election_id) is not grant:
                    raise UserNotAllowedError("Ihre Wahlfreigabe ist abgelaufen. Bitte identifizieren Sie sich erneut.")

            result = vote_submission_service.submit_vote(
                uid=user["uid"], election_id=election_id,
                wahlkreis_nummer=area["wahlkreisNummer"], bundesland=area["bundesland"],
                first_vote_candidacy_id=data.get("firstVoteCandidacyId"),
                second_vote_party_id=data.get("secondVotePartyId"),
                authorization_check=authorization_check,
                document_hash=grant["documentHash"],
            )
            voting_grants.pop(user["uid"], None)
            verification_sessions.pop(user["uid"], None)

        return jsonify({
            "success": True,
            **result,
        })

    except AlreadyVotedError as e:
        with _voting_lock:
            voting_grants.pop(user["uid"], None)

        return jsonify({
            "success": False,
            "saved": False,
            "code": getattr(e, "code", "ALREADY_VOTED"),
            "message": str(e),
        }), 409

    except UserNotAllowedError as e:

        return jsonify({
            "success": False,
            "saved": False,
            "code": "VERIFICATION_REQUIRED",
            "message": str(e),
        }), 403

    except FileNotFoundError as e:

        print(
            "Wahldaten nicht gefunden:",
            e,
        )

        return jsonify({
            "success": False,
            "saved": False,
            "message":
                "Die Wahldaten wurden nicht gefunden.",
        }), 404

    except requests.RequestException as e:

        print(
            "Kandidatenquelle Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "saved": False,
            "message":
                "Die Kandidatendaten konnten momentan nicht geladen werden.",
        }), 502

    except (ValueError, TypeError) as e:

        return jsonify({
            "success": False,
            "saved": False,
            "message": str(e),
        }), 400

    except Exception as e:

        print(
            "Fehler beim Speichern der Stimme:",
            e,
        )

        return jsonify({
            "success": False,
            "saved": False,
            "message":
                "Die Stimme konnte nicht gespeichert werden.",
        }), 500


# ============================================================
# WAHLERGEBNISSE / STATISTIKEN
# ============================================================

@app.route(
    "/elections/<election_id>/results",
    methods=["GET"],
)
def election_results(
    election_id,
):

    try:

        result = (
            results_service
            .get_results(
                election_id
            )
        )

        return jsonify({
            "success": True,
            **result,
        })

    except Exception as e:

        print(
            "Ergebnis-Auswertung Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Die Wahlergebnisse konnten nicht geladen werden.",
        }), 500


# ============================================================
# WAHLSTATUS DES ANGEMELDETEN BENUTZERS
# ============================================================

@app.route(
    "/elections/<election_id>/voting-status",
    methods=["GET"],
)
def voting_status(
    election_id,
):

    user = get_authenticated_user()

    if user is None:
        return jsonify({
            "success": False,
            "message":
                "Sie sind nicht authentifiziert.",
        }), 401

    try:
        uid = user["uid"]

        user_snapshot = (
            db
            .collection("users")
            .document(uid)
            .get()
        )

        if not user_snapshot.exists:
            return jsonify({
                "success": False,
                "message":
                    "Das Benutzerkonto wurde nicht gefunden.",
            }), 404

        user_data = (
            user_snapshot.to_dict()
            or {}
        )

        voter_snapshot = (
            db
            .collection("elections")
            .document(election_id)
            .collection("voters")
            .document(uid)
            .get()
        )

        voter_data = (
            voter_snapshot.to_dict()
            if voter_snapshot.exists
            else {}
        ) or {}

        grant = _active_voting_grant(uid, election_id)
        return jsonify({
            "success": True,
            "electionId": election_id,
            "blocked":
                user_data.get("blocked") is True,
            "isVerified":
                grant is not None and user_data.get("blocked") is not True and voter_data.get("hasVoted") is not True,
            "remainingSeconds": _remaining_seconds(grant) if grant else 0,
            "hasVoted":
                voter_data.get("hasVoted") is True,
        })

    except Exception as e:

        print(
            "Wahlstatus Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Der Wahlstatus konnte nicht geladen werden.",
        }), 500


# ============================================================
# ZWEI-SEITEN-PERSONALAUSWEIS / MRZ-PRÜFUNG
# ============================================================

MRZ_WHITELIST = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789<"


def _mrz_character_value(character):
    if character == "<":
        return 0

    if character.isdigit():
        return int(character)

    if "A" <= character <= "Z":
        return ord(character) - ord("A") + 10

    raise ValueError(
        f"Ungültiges MRZ-Zeichen: {character}"
    )


def _mrz_check_digit(value):
    weights = (7, 3, 1)

    total = 0

    for index, character in enumerate(value):
        total += (
            _mrz_character_value(character)
            * weights[index % 3]
        )

    return str(total % 10)


def _normalize_mrz_line(raw_line):
    line = raw_line.upper()
    line = (
        line
        .replace("«", "<")
        .replace("‹", "<")
        .replace("〈", "<")
    )

    line = re.sub(
        r"\s+",
        "",
        line,
    )

    line = re.sub(
        r"[^A-Z0-9<]",
        "",
        line,
    )

    return line


def _mrz_date_to_display(value, *, birth_date=False):
    if not re.fullmatch(r"\d{6}", value):
        return None

    yy = int(value[0:2])
    mm = int(value[2:4])
    dd = int(value[4:6])

    try:
        if birth_date:
            today = date.today()

            possible_years = [
                2000 + yy,
                1900 + yy,
            ]

            valid_years = []

            for year in possible_years:
                candidate = date(
                    year,
                    mm,
                    dd,
                )

                age = (
                    today.year
                    - candidate.year
                    - (
                        (today.month, today.day)
                        < (candidate.month, candidate.day)
                    )
                )

                # Die WahlApp ist für Wahlberechtigte gedacht.
                # Dadurch lässt sich die MRZ-Jahrhundertangabe
                # ohne Namens- oder Datumsraten auflösen.
                if 18 <= age <= 120:
                    valid_years.append(year)

            if len(valid_years) != 1:
                return None

            year = valid_years[0]
        else:
            # Personalausweise haben ein Ablaufdatum in der Zukunft
            # bzw. in einem realistischen aktuellen Jahrhundert.
            current_year = date.today().year
            century = (current_year // 100) * 100
            year = century + yy

            if year < current_year - 15:
                year += 100

        parsed = date(
            year,
            mm,
            dd,
        )

        return parsed.strftime(
            "%d.%m.%Y"
        )

    except ValueError:
        return None


def _run_front_document_ocr(image):
    """
    Robuste, aber bewusst kompakte OCR der Vorderseite.
    EXIF-Orientierung wird berücksichtigt. Namen werden niemals
    geraten oder automatisch korrigiert.
    """
    base = ImageOps.exif_transpose(image).convert("RGB")

    scale = max(
        2,
        min(5, int(3200 / max(base.width, 1))),
    )
    enlarged = base.resize(
        (base.width * scale, base.height * scale),
        Image.Resampling.LANCZOS,
    )

    gray = ImageOps.autocontrast(ImageOps.grayscale(enlarged))
    contrast = ImageEnhance.Contrast(
        ImageEnhance.Sharpness(gray).enhance(2.2)
    ).enhance(1.30)

    gray_array = np.array(contrast)
    _, otsu_array = cv2.threshold(
        gray_array,
        0,
        255,
        cv2.THRESH_BINARY + cv2.THRESH_OTSU,
    )

    jobs = [
        (enlarged, 6),
        (gray, 6),
        (contrast, 11),
        (Image.fromarray(otsu_array), 6),
    ]

    texts = []
    for variant, psm in jobs:
        candidate_text = pytesseract.image_to_string(
            variant,
            lang="deu",
            config=f"--oem 3 --psm {psm}",
        )
        if (
            candidate_text
            and candidate_text.strip()
            and candidate_text not in texts
        ):
            texts.append(candidate_text)

    return texts


def _front_is_residence_permit(texts):
    combined = "\n".join(texts).upper()
    compact = re.sub(
        r"[^A-ZÄÖÜ0-9]",
        "",
        combined,
    )

    return (
        "AUFENTHALTSTITEL" in compact
        or "RESIDENCEPERMIT" in compact
        or "AUFENTHALTSERLAUBNIS" in compact
    )


def _front_is_german_personalausweis(texts):
    combined = "\n".join(texts).upper()

    compact = re.sub(
        r"[^A-ZÄÖÜ0-9]",
        "",
        combined,
    )

    # Aufenthaltstitel sollen für die Wahlverifikation
    # ausdrücklich nicht akzeptiert werden.
    if _front_is_residence_permit(texts):
        return False

    # Tesseract kann aus PERSONALAUSWEIS z. B. KAUSWEIS oder
    # BERSONALAUSWEIS machen. Deshalb prüfen wir nicht auf ein
    # einziges starres Wort, sondern auf zwei unabhängige Signale:
    # Deutschland/Deutsch + den Bestandteil AUSWEIS.
    germany_signal = (
        "DEUTSCHLAND" in compact
        or "DEUTSCH" in compact
        or "BUNDESREPUBLIK" in compact
    )

    id_card_signal = (
        "PERSONALAUSWEIS" in compact
        or "AUSWEIS" in compact
        or "IDENTITYCARD" in compact
        or "CARTEDIDENTITE" in compact
    )

    return germany_signal and id_card_signal


def _extract_visible_front_names(texts):
    """
    Sammelt nur exakt gelesene sichtbare Namenswerte.
    Es werden keine Buchstaben hinzugefügt, entfernt oder geraten.
    """
    surname_counter = Counter()
    forename_counter = Counter()

    for text in texts:
        lines = _clean_ocr_lines(
            text
        )

        surname = _extract_label_name(
            lines,
            r"(?:\[A\]\s*)?NAME\s*/\s*SURNAME|"
            r"\bNAME\b.*\bSURNAME\b",
            skip_pattern=(
                r"GEBURTSNAME|NAME AT BIRTH|"
                r"NOM DE NAISSANCE"
            ),
        )

        forename = _extract_label_name(
            lines,
            r"VORNAMEN|GIVEN NAMES|PRENOMS|PRÉNOMS",
        )

        if surname:
            surname_counter[
                _clean_name(surname)
            ] += 1

        if forename:
            forename_counter[
                _clean_name(forename)
            ] += 1

    return (
        surname_counter,
        forename_counter,
    )


def _run_back_mrz_ocr(image, *, rotation=0):
    """
    Robuste OCR der TD1-MRZ auf der Rückseite.

    Es werden zwei Strategien kombiniert:
    1. mehrere OCR-Läufe über den gesamten unteren MRZ-Bereich,
    2. zusätzliche OCR-Läufe über drei einzelne horizontale MRZ-Zeilen.

    Namen werden dabei niemals geraten oder automatisch verändert.
    """
    base = ImageOps.exif_transpose(image).convert("RGB")
    oriented = (
        base
        if rotation == 0
        else base.rotate(rotation, expand=True)
    )

    texts = []

    def add_text(candidate_text):
        if (
            candidate_text
            and candidate_text.strip()
            and candidate_text not in texts
        ):
            texts.append(candidate_text)

    def build_variants(region, scale=3):
        enlarged = region.resize(
            (
                max(region.width * scale, 1),
                max(region.height * scale, 1),
            ),
            Image.Resampling.LANCZOS,
        )

        gray = ImageOps.autocontrast(
            ImageOps.grayscale(enlarged)
        )

        sharp = ImageEnhance.Sharpness(gray).enhance(2.2)
        contrast = ImageEnhance.Contrast(sharp).enhance(1.35)

        gray_array = np.array(gray)
        _, otsu_array = cv2.threshold(
            gray_array,
            0,
            255,
            cv2.THRESH_BINARY + cv2.THRESH_OTSU,
        )

        adaptive_array = cv2.adaptiveThreshold(
            gray_array,
            255,
            cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
            cv2.THRESH_BINARY,
            41,
            13,
        )

        return [
            gray,
            contrast,
            Image.fromarray(otsu_array),
            Image.fromarray(adaptive_array),
        ]

    # Gesamter MRZ-Bereich. Mehrere Startpunkte helfen bei leicht
    # unterschiedlichen Zuschnitten der Rückseite.
    for start_ratio in (0.48, 0.52, 0.56, 0.60):
        region = oriented.crop(
            (
                0,
                int(oriented.height * start_ratio),
                oriented.width,
                oriented.height,
            )
        )

        for variant in build_variants(region, scale=3):
            add_text(
                pytesseract.image_to_string(
                    variant,
                    lang="eng",
                    config=(
                        "--oem 3 --psm 6 "
                        f"-c tessedit_char_whitelist={MRZ_WHITELIST}"
                    ),
                )
            )

    # Die drei TD1-Zeilen werden zusätzlich einzeln gelesen. Das ist
    # bei Sicherheitsmustern oft deutlich stabiler als ein einziger
    # OCR-Lauf über alle drei Zeilen zusammen.
    line_bands = (
        (0.60, 0.72),
        (0.68, 0.82),
        (0.76, 0.92),
    )

    for start_ratio, end_ratio in line_bands:
        region = oriented.crop(
            (
                0,
                int(oriented.height * start_ratio),
                oriented.width,
                int(oriented.height * end_ratio),
            )
        )

        for variant in build_variants(region, scale=4):
            add_text(
                pytesseract.image_to_string(
                    variant,
                    lang="eng",
                    config=(
                        "--oem 3 --psm 7 "
                        f"-c tessedit_char_whitelist={MRZ_WHITELIST}"
                    ),
                )
            )

    return texts

def _normalize_numeric_mrz_field(value):
    """
    Normalisiert nur Zeichen an Positionen, die laut TD1-Spezifikation
    zwingend numerisch sein müssen. Das ist keine Namenskorrektur.
    Anschließend müssen weiterhin die MRZ-Prüfziffern stimmen.
    """
    mapping = {
        "O": "0",
        "Q": "0",
        "D": "0",
        "I": "1",
        "L": "1",
        "Z": "2",
        "S": "5",
        "G": "6",
        "B": "8",
    }

    result = []

    for character in value.upper():
        if character.isdigit():
            result.append(character)
        elif character in mapping:
            result.append(mapping[character])
        else:
            return None

    return "".join(result)


def _collect_td1_mrz_components(texts):
    """
    Liest die TD1-MRZ robust aus mehreren echten OCR-Ergebnissen.

    Sicherheitsprinzip:
    - Namen werden niemals korrigiert oder geraten.
    - Numerische Pflichtfelder dürfen nur positionsabhängig für
      typische OCR-Glyphen normalisiert werden.
    - Dokumentnummer, Geburtsdatum und Ablaufdatum werden erst dann
      akzeptiert, wenn ihre offiziellen MRZ-Prüfziffern stimmen.
    """
    document_candidates = Counter()
    detail_candidates = Counter()
    surname_candidates = Counter()
    forename_candidates = Counter()
    name_pair_candidates = Counter()

    raw_line_candidates = []

    for text in texts:
        for raw_line in text.splitlines():
            line = _normalize_mrz_line(raw_line)

            if not line:
                continue

            raw_line_candidates.append(line)

            # ------------------------------------------------
            # Zeile 1: IDD<< + 9-stellige Dokumentnummer + Prüfziffer
            # ------------------------------------------------
            # Nur die festen Strukturzeichen werden tolerant gelesen.
            for document_match in re.finditer(
                r"(?:I|1)?DD[<KX]{2}"
                r"([A-Z0-9]{9})([0-9ILO])",
                line,
            ):
                document_number = document_match.group(1)
                raw_check = document_match.group(2)
                document_check = (
                    "1" if raw_check in {"I", "L"}
                    else "0" if raw_check == "O"
                    else raw_check
                )

                if (
                    re.fullmatch(r"[A-Z0-9]{9}", document_number)
                    and _mrz_check_digit(document_number)
                    == document_check
                ):
                    document_candidates[
                        (document_number, document_check)
                    ] += 1

            # ------------------------------------------------
            # Zeile 2: YYMMDD + Check + Sex + Ablauf + Check + D<<
            # ------------------------------------------------
            # Tesseract verwechselt in den NUMERISCHEN Feldern oft
            # 0/O/D, 1/I/L usw. Diese Zeichen dürfen dort normalisiert
            # werden, aber nur wenn danach die Prüfziffern stimmen.
            for match in re.finditer(
                r"([A-Z0-9]{6})([A-Z0-9])"
                r"([<KMXF])"
                r"([A-Z0-9]{6})([A-Z0-9])"
                r"([A-Z0-9<KX]{3})",
                line,
            ):
                (
                    raw_birth,
                    raw_birth_check,
                    raw_sex,
                    raw_expiry,
                    raw_expiry_check,
                    raw_nationality,
                ) = match.groups()

                birth_value = _normalize_numeric_mrz_field(raw_birth)
                birth_check = _normalize_numeric_mrz_field(raw_birth_check)
                expiry_value = _normalize_numeric_mrz_field(raw_expiry)
                expiry_check = _normalize_numeric_mrz_field(raw_expiry_check)

                if (
                    birth_value is None
                    or birth_check is None
                    or expiry_value is None
                    or expiry_check is None
                    or len(birth_check) != 1
                    or len(expiry_check) != 1
                ):
                    continue

                sex = "<" if raw_sex == "K" else raw_sex

                nationality = raw_nationality
                nationality_first = nationality[0]
                nationality_fillers = nationality[1:]

                # An dieser festen TD1-Position muss bei einem deutschen
                # Personalausweis D<< stehen. 0/O/Q sind typische OCR-
                # Verwechslungen für das gedruckte D; K/X für '<'.
                if nationality_first in {"0", "O", "Q"}:
                    nationality_first = "D"

                nationality_fillers = "".join(
                    "<" if ch in {"K", "X"} else ch
                    for ch in nationality_fillers
                )

                nationality_marker = (
                    nationality_first + nationality_fillers
                )

                if nationality_marker != "D<<":
                    continue

                if _mrz_check_digit(birth_value) != birth_check:
                    continue

                if _mrz_check_digit(expiry_value) != expiry_check:
                    continue

                # Auch das Datum selbst muss plausibel sein.
                if _mrz_date_to_display(
                    birth_value,
                    birth_date=True,
                ) is None:
                    continue

                if _mrz_date_to_display(
                    expiry_value,
                    birth_date=False,
                ) is None:
                    continue

                detail_candidates[
                    (
                        birth_value,
                        sex,
                        expiry_value,
                        "D<<",
                    )
                ] += 1

            # ------------------------------------------------
            # Zeile 3: Nachname<<Vorname(n)
            # ------------------------------------------------
            # Hier wird bewusst NICHT normalisiert. Ein Name muss exakt
            # so aus mindestens einer echten OCR-Quelle stammen.
            name_match = re.search(
                r"([A-Z]{2,})<<"
                r"([A-Z]{2,}(?:<[A-Z]{2,})*)",
                line,
            )

            if name_match:
                surname = name_match.group(1)

                rest = line[
                    name_match.end(1) + 2:
                ]

                forename_raw = rest.split("<<", 1)[0]

                forename = (
                    forename_raw
                    .replace("<", " ")
                    .strip()
                )

                forename = re.sub(r"\s+", " ", forename)

                if (
                    surname not in {"IDD", "DEU", "D"}
                    and 2 <= len(surname) <= 45
                    and 2 <= len(forename) <= 60
                    and re.fullmatch(r"[A-ZÄÖÜ -]+", surname)
                    and re.fullmatch(r"[A-ZÄÖÜ -]+", forename)
                ):
                    surname_candidates[surname] += 1
                    forename_candidates[forename] += 1
                    name_pair_candidates[(surname, forename)] += 1

    return {
        "documentCandidates": document_candidates,
        "detailCandidates": detail_candidates,
        "surnameCandidates": surname_candidates,
        "forenameCandidates": forename_candidates,
        "namePairCandidates": name_pair_candidates,
        "rawLineCandidates": raw_line_candidates,
    }

def _front_exact_tokens(texts):
    """
    Exakte, sichtbare Wörter der Vorderseite.
    Diese Funktion korrigiert keine Zeichen; sie dient nur dazu,
    einen identischen MRZ-OCR-Treffer durch eine zweite Quelle
    zu bestätigen.
    """
    tokens = set()

    for text in texts:
        upper_text = text.upper()

        for token in re.findall(
            r"[A-ZÄÖÜ]{2,45}",
            upper_text,
        ):
            tokens.add(
                token
            )

    return tokens


def _choose_counter_value(counter, *, require_majority=False):
    if not counter:
        return None, 0

    ranked = counter.most_common()

    best_value, best_count = (
        ranked[0]
    )

    if len(ranked) == 1:
        if (
            require_majority
            and best_count < 2
        ):
            return None, best_count

        return best_value, best_count

    second_count = ranked[1][1]

    if best_count > second_count:
        if (
            require_majority
            and best_count < 2
        ):
            return None, best_count

        return best_value, best_count

    return None, best_count


def _choose_exact_name_component(
    counter,
    front_tokens,
):
    """
    Wählt einen Namen ohne Buchstaben zu verändern:

    1. Exakter MRZ-Treffer = exakter sichtbarer Vorderseiten-Treffer,
       oder
    2. derselbe unveränderte MRZ-Wert wird in mindestens zwei
       unterschiedlichen OCR-Varianten eindeutig wiederholt.

    Bei Gleichstand oder widersprüchlichen Namen wird abgelehnt.
    """
    if not counter:
        return None, 0

    ranked = counter.most_common()
    best_candidate, best_count = ranked[0]
    second_count = (
        ranked[1][1]
        if len(ranked) > 1
        else 0
    )

    normalized_best = best_candidate.replace(" ", "")

    if (
        normalized_best in front_tokens
        and len(normalized_best) >= 3
    ):
        return best_candidate, best_count

    if (
        best_count >= 2
        and best_count > second_count
    ):
        return best_candidate, best_count

    return None, best_count

def _front_complete_name_lines(texts):
    """Exact full text lines, not arbitrary substrings or repaired names.

    Only the printed field marker [a] is removed when present; no
    letters within a name are modified. Spaces/hyphens are separators.
    """
    values = set()
    for text in texts:
        for line in text.splitlines():
            line = line.strip().upper()
            line = re.sub(r"^\[\s*A\s*\]\s*", "", line)
            if not re.fullmatch(r"[A-Z]+(?:[ \t-]+[A-Z]+)*", line):
                continue
            values.add(re.sub(r"[ \t-]+", " ", line))
    return values


def _front_labelled_name_pairs(texts):
    """Find complete field values in a single OCR pass, without name repair.

    Multilingual label punctuation and line wrapping can vary. Only known
    label continuations and explicit field markers may be skipped/removed.
    Ambiguous or conflicting field evidence is never resolved by guessing.
    """
    marker = re.compile(r"^\s*(?:\[\s*[AB]\s*\]|\(\s*[AB]\s*\))\s*")
    surname_label = re.compile(r"^(?:NAME\s*[/.: -]*\s*SURNAME|SURNAME)(?:\s*[/.: -]*\s*NOM)?[ /.:;-]*$")
    forename_label = re.compile(r"^(?:VORNAMEN?|GIVEN\s+NAMES?)(?:\s*[/.: -]*\s*GIVEN\s+NAMES?)?(?:\s*[/.: -]*\s*PR[EÉ]NOMS?)?[ /.:;-]*$")
    surname_cont = re.compile(r"^(?:[/.: -]*)(?:SURNAME(?:\s*[/.: -]*\s*NOM)?|NOM)[ /.:;-]*$")
    forename_cont = re.compile(r"^(?:[/.: -]*)(?:GIVEN\s+NAMES?(?:\s*[/.: -]*\s*PR[EÉ]NOMS?)?|PR[EÉ]NOMS?)[ /.:;-]*$")
    other_label = re.compile(
        r"\b(?:GEBURTSNAME|GEBURTSDATUM|GEBURTSORT|GEBURTSTAG|"
        r"STAATSANGEH[OÖ]RIGKEIT|G[UÜ]LTIG|NATIONALITY|DATE OF BIRTH|"
        r"PLACE OF BIRTH|NAME AT BIRTH|EXPIRY|SURNAME|VORNAMEN?|"
        r"GIVEN NAMES?|PERSONALAUSWEIS|IDENTITY CARD|BUNDESREPUBLIK|"
        r"NOM|NAME|PR[EÉ]NOMS?)\b"
    )
    pairs = set()
    for text in texts:
        lines = _clean_ocr_lines(text.upper())
        surnames, forenames = set(), set()
        for index, line in enumerate(lines[:-1]):
            label = marker.sub("", line)
            if surname_label.fullmatch(label):
                target, continuation = surnames, surname_cont
            elif forename_label.fullmatch(label):
                target, continuation = forenames, forename_cont
            else:
                continue
            pos = index + 1
            while pos < len(lines) and pos <= index + 2 and continuation.fullmatch(lines[pos]):
                pos += 1
            if pos >= len(lines) or pos > index + 3:
                continue
            value = marker.sub("", lines[pos])
            if other_label.search(value):
                continue
            if not re.fullmatch(r"[A-Z]{2,}(?:[ -]+[A-Z]{2,})*", value):
                continue
            target.add(re.sub(r"[ -]+", " ", value))
        if len(surnames) == 1 and len(forenames) == 1:
            pairs.add((next(iter(surnames)), next(iter(forenames))))
    return pairs


def _run_front_name_ocr(image):
    """Extra OCR on the front, used only when the initial name check fails."""
    base = ImageOps.exif_transpose(image).convert("RGB")
    scale = max(1.0, min(5.0, 3200 / max(base.width, 1)))
    enlarged = base.resize(
        (round(base.width * scale), round(base.height * scale)),
        Image.Resampling.LANCZOS,
    )
    gray = ImageOps.autocontrast(ImageOps.grayscale(enlarged))
    jobs = [(gray, 3), (gray, 4)]
    # On a landscape, tightly framed ID the name fields are on the right.
    # Cropped results still require both actual field labels.
    if 1.35 <= base.width / max(base.height, 1) <= 1.9:
        panel = gray.crop((int(gray.width * 0.36), int(gray.height * 0.16),
                           gray.width, int(gray.height * 0.64)))
        panel_sharp = ImageEnhance.Contrast(
            ImageEnhance.Sharpness(panel).enhance(2.0)
        ).enhance(1.3)
        jobs.extend([(panel, 6), (panel, 11), (panel_sharp, 6),
                     (panel_sharp, 4)])
    texts = []
    for variant, psm in jobs:
        value = pytesseract.image_to_string(
            variant, lang="deu", config=f"--oem 3 --psm {psm}"
        )
        if value and value.strip() and value not in texts:
            texts.append(value)
    return texts


def _front_distinct_name_lines(pair, texts, *, complete_only=False):
    """Require separate, ordered front-side name lines in one OCR pass.

    One token or line must never confirm both fields. Known label lines
    cannot confirm a person's name. Do not repair or guess name letters.
    """
    surname, forename = pair
    labels = re.compile(
        r"\b(?:GEBURTSNAME|GEBURTSDATUM|GEBURTSTAG|GEBURTSORT|"
        r"STAATSANGEH[OÖ]RIGKEIT|G[UÜ]LTIG|NATIONALITY|DATE OF BIRTH|"
        r"PLACE OF BIRTH|NAME AT BIRTH|EXPIRY|SURNAME|VORNAMEN?|"
        r"GIVEN NAMES?|PERSONALAUSWEIS|IDENTITY CARD|BUNDESREPUBLIK|"
        r"NOM|NAME|PR[EÉ]NOMS?)\b"
    )
    for text in texts:
        surname_rows, forename_rows = [], []
        for index, line in enumerate(text.upper().splitlines()):
            if labels.search(line):
                continue
            values = _front_complete_name_lines([line])
            if not complete_only:
                values |= _front_exact_tokens([line])
            if surname in values:
                surname_rows.append(index)
            if forename in values:
                forename_rows.append(index)
        if any(s < f for s in surname_rows for f in forename_rows):
            return True
    return False


def _choose_exact_name_pair(pair_counter, front_texts, extra_name_texts=()):
    """Prefer exact field evidence; fallback requires separate name lines.

    Never use OCR frequency to resolve competing confirmed name pairs.
    """
    pairs = list(pair_counter)
    strict_matches = [
        pair for pair in pairs
        if _front_distinct_name_lines(pair, front_texts, complete_only=True)
    ]
    word_matches = [
        pair for pair in pairs
        if _front_distinct_name_lines(pair, front_texts)
    ]
    labelled = _front_labelled_name_pairs(list(front_texts) + list(extra_name_texts))
    if labelled:
        matches = [pair for pair in pairs if pair in labelled]
        if len(labelled) != 1:
            matches = []
    else:
        matches = list(dict.fromkeys(strict_matches + word_matches))
    print(
        "[MRZ V3] Vollzeilen-Treffer:", len(strict_matches),
        "Wortgenaue Treffer:", len(word_matches),
        "Feldbezogene Namenspaare:", len(labelled),
        "Eindeutiger Abgleich:", len(matches) == 1,
        flush=True,
    )
    if len(matches) != 1:
        return None, 0, len(matches)
    pair = matches[0]
    return pair, pair_counter[pair], 1


def _extract_verified_german_mrz(
    back_image,
    front_texts,
    front_image=None,
):
    mrz_texts = _run_back_mrz_ocr(
        back_image,
        rotation=0,
    )

    collected = (
        _collect_td1_mrz_components(
            mrz_texts
        )
    )

    # Nur wenn die normale Orientierung nicht genug strukturierte
    # MRZ-Daten liefert, folgt ein 180°-Fallback.
    if (
        not collected["documentCandidates"]
        or not collected["detailCandidates"]
        or not collected["surnameCandidates"]
        or not collected["forenameCandidates"]
    ):
        fallback_texts = _run_back_mrz_ocr(
            back_image,
            rotation=180,
        )
        for text in fallback_texts:
            if text not in mrz_texts:
                mrz_texts.append(text)
        collected = _collect_td1_mrz_components(
            mrz_texts
        )

    document_value, document_count = (
        _choose_counter_value(
            collected[
                "documentCandidates"
            ]
        )
    )

    detail_value, detail_count = (
        _choose_counter_value(
            collected[
                "detailCandidates"
            ]
        )
    )

    name_pair, pair_count, front_match_count = _choose_exact_name_pair(
        collected["namePairCandidates"], front_texts
    )
    if (name_pair is None and document_value is not None
            and detail_value is not None and front_image is not None):
        extra_name_texts = _run_front_name_ocr(front_image)
        name_pair, pair_count, front_match_count = _choose_exact_name_pair(
            collected["namePairCandidates"], front_texts, extra_name_texts
        )
    # Only choose an observed pair that is confirmed by the front side.
    surname, forename = name_pair if name_pair is not None else (None, None)
    surname_count = collected["surnameCandidates"].get(surname, 0)
    forename_count = collected["forenameCandidates"].get(forename, 0)

    # Privacy-safe diagnostics: no names, MRZ data or document numbers.
    print(
        "[MRZ] Dokumentnummer eindeutig:", document_value is not None,
        "Datumsfelder eindeutig:", detail_value is not None,
        "Namenspaare:", len(collected["namePairCandidates"]),
        "Vorderseitenabgleich:", front_match_count,
        "Bestaetigtes Namenspaar:", name_pair is not None,
        flush=True,
    )

    if (
        document_value is None
        or detail_value is None
        or surname is None
        or forename is None
    ):
        return {
            "valid": False,
            "message": (
                "Name und Vorname konnten nicht eindeutig zwischen "
                "Vorderseite und Rückseite abgeglichen werden. Bitte "
                "fotografieren Sie beide Seiten erneut scharf und vollständig."
                if document_value is not None and detail_value is not None
                else "Die Dokumentnummer oder Datumsfelder der MRZ konnten "
                "nicht eindeutig geprüft werden. Bitte fotografieren Sie "
                "die Rückseite erneut scharf, gerade und vollständig."
            ),
            "rawTexts": mrz_texts,
            "confidence": {
                "document": document_count,
                "details": detail_count,
                "surname": surname_count,
                "forename": forename_count,
                "namePair": pair_count,
                "frontMatches": front_match_count,
            },
        }

    document_number, _ = (
        document_value
    )

    (
        birth_value,
        sex,
        expiry_value,
        nationality_marker,
    ) = detail_value

    date_of_birth = (
        _mrz_date_to_display(
            birth_value,
            birth_date=True,
        )
    )

    expiry_date = (
        _mrz_date_to_display(
            expiry_value,
            birth_date=False,
        )
    )

    if (
        date_of_birth is None
        or expiry_date is None
        or nationality_marker != "D<<"
    ):
        return {
            "valid": False,
            "message": (
                "Die MRZ enthält keine eindeutig gültigen "
                "deutschen Personalausweisdaten."
            ),
            "rawTexts": mrz_texts,
            "confidence": {
                "document": document_count,
                "details": detail_count,
                "surname": surname_count,
                "forename": forename_count,
                "namePair": pair_count,
                "frontMatches": front_match_count,
            },
        }

    return {
        "valid": True,
        "message": (
            "MRZ-Prüfung erfolgreich."
        ),
        "documentNumber":
            document_number,
        "surname":
            surname,
        "forename":
            forename,
        "dateOfBirth":
            date_of_birth,
        "dateOfExpiry":
            expiry_date,
        "sex":
            sex,
        "nationality":
            "DEU",
        "rawTexts":
            mrz_texts,
        "confidence": {
            "document": document_count,
            "details": detail_count,
            "surname": surname_count,
            "forename": forename_count,
                "namePair": pair_count,
                "frontMatches": front_match_count,
        },
    }


def _run_back_address_ocr(image):
    """
    Zielgerichtete OCR des Anschriftfeldes auf der Rückseite.
    Dunkle Textpixel werden vom Sicherheitsmuster getrennt; das ist
    für deutsche Personalausweise deutlich stabiler als Vollbild-OCR.
    """
    image = ImageOps.exif_transpose(image).convert("RGB")
    texts = []

    # Anschriftfeld: oberer rechter Bereich der Rückseite.
    region = image.crop(
        (
            int(image.width * 0.38),
            0,
            int(image.width * 0.99),
            int(image.height * 0.27),
        )
    )

    for scale in (1, 2):
        candidate = (
            region
            if scale == 1
            else region.resize(
                (region.width * scale, region.height * scale),
                Image.Resampling.LANCZOS,
            )
        )
        gray = ImageOps.grayscale(candidate)
        array = np.array(gray)

        for threshold_value in (55, 65, 75, 85):
            binary = Image.fromarray(
                np.where(
                    array > threshold_value,
                    255,
                    0,
                ).astype(np.uint8)
            )

            candidate_text = pytesseract.image_to_string(
                binary,
                lang="deu",
                config="--oem 3 --psm 6",
            )

            if (
                candidate_text
                and candidate_text.strip()
                and candidate_text not in texts
            ):
                texts.append(candidate_text)

    # Ein einziger breiter Fallback für leicht anders positionierte Fotos.
    fallback_region = image.crop(
        (
            int(image.width * 0.25),
            0,
            image.width,
            int(image.height * 0.38),
        )
    )
    fallback_gray = ImageOps.autocontrast(
        ImageOps.grayscale(fallback_region)
    )
    fallback_text = pytesseract.image_to_string(
        fallback_gray,
        lang="deu",
        config="--oem 3 --psm 11",
    )
    if (
        fallback_text
        and fallback_text.strip()
        and fallback_text not in texts
    ):
        texts.append(fallback_text)

    return texts


def _extract_address_from_back_side(back_image):
    texts = _run_back_address_ocr(
        back_image
    )

    postal_candidates = Counter()
    street_candidates = Counter()

    postal_pattern = re.compile(
        r"\b(?P<plz>\d{5})\s+"
        r"(?P<ort>[A-ZÄÖÜ][A-ZÄÖÜß\- ]{2,35})\b",
        re.IGNORECASE,
    )

    street_pattern = re.compile(
        r"\b(?P<strasse>"
        r"[A-ZÄÖÜ][A-ZÄÖÜß\- ]{1,35}?"
        r"(?:STR(?:ASSE|AẞE)?|WEG|PLATZ|ALLEE|"
        r"GASSE|RING|DAMM|UFER|STEIG)"
        r")\.?\s+"
        r"(?P<hausnummer>\d{1,4}[A-Z]?"
        r"(?:\s*[-/]\s*\d{1,4}[A-Z]?)?)\b",
        re.IGNORECASE,
    )

    for text in texts:
        lines = [
            re.sub(
                r"\s+",
                " ",
                line.strip(),
            )
            for line in text.splitlines()
            if line.strip()
        ]

        for line in lines:
            upper_line = line.upper()

            postal_match = (
                postal_pattern.search(
                    upper_line
                )
            )

            if postal_match:
                ort = (
                    postal_match.group(
                        "ort"
                    )
                    .strip(" ,.;:-")
                )

                # Offensichtliche Folgefelder nicht an den Ortsnamen hängen.
                ort = re.split(
                    r"\b(?:KNOOP|STRASSE|STR\.|AUSSTELLUNG|BEHÖRDE|AUTHORITY)\b",
                    ort,
                    maxsplit=1,
                    flags=re.IGNORECASE,
                )[0].strip()

                if 2 <= len(ort) <= 35:
                    postal_candidates[
                        (
                            postal_match.group(
                                "plz"
                            ),
                            ort,
                        )
                    ] += 1

            street_match = (
                street_pattern.search(
                    upper_line
                )
            )

            if street_match:
                street_name = (
                    street_match.group(
                        "strasse"
                    )
                    .strip(" ,.;:-")
                )

                house_number = (
                    street_match.group(
                        "hausnummer"
                    )
                    .replace(" ", "")
                )

                street_candidates[
                    (
                        street_name,
                        house_number,
                    )
                ] += 1

        # Manche Tesseract-Läufe teilen Straße und Hausnummer
        # auf mehrere Zeilen. Deshalb zusätzlich kompakt auswerten.
        compact_text = " ".join(lines).upper()

        for street_match in street_pattern.finditer(
            compact_text
        ):
            street_name = (
                street_match.group(
                    "strasse"
                )
                .strip(" ,.;:-")
            )

            house_number = (
                street_match.group(
                    "hausnummer"
                )
                .replace(" ", "")
            )

            street_candidates[
                (
                    street_name,
                    house_number,
                )
            ] += 1

    address = {
        "strasse": None,
        "hausnummer": None,
        "plz": None,
        "ort": None,
    }

    if postal_candidates:
        (
            plz,
            ort,
        ), _ = (
            postal_candidates
            .most_common(1)[0]
        )

        address["plz"] = plz
        address["ort"] = ort

    if street_candidates:
        (
            street_name,
            house_number,
        ), _ = (
            street_candidates
            .most_common(1)[0]
        )

        address["strasse"] = (
            street_name
        )

        address["hausnummer"] = (
            house_number
        )

    return (
        address,
        texts,
    )


@app.route(
    "/identity-document/verify",
    methods=["POST"],
)
def verify_identity_document():
    user = get_authenticated_user()
    if user is None:
        return jsonify(success=False, message="Bitte melden Sie sich erneut an."), 401
    uid = user["uid"]
    session = _reset_identity_attempt(uid)
    if "frontImage" not in request.files or "backImage" not in request.files:
        return jsonify(success=False, message="Bitte fotografieren Sie beide Seiten Ihres Personalausweises."), 400
    try:
        front_bytes = request.files["frontImage"].read()
        back_bytes = request.files["backImage"].read()
        front_image = Image.open(io.BytesIO(front_bytes))
        back_image = Image.open(io.BytesIO(back_bytes))
        front_texts = _run_front_document_ocr(front_image)
        if _front_is_residence_permit(front_texts):
            return jsonify(success=True, verificationPassed=False, message="Bitte verwenden Sie einen deutschen Personalausweis.")
        mrz_result = _extract_verified_german_mrz(back_image, front_texts, front_image)
        if os.getenv("WAHLAPP_OCR_DEBUG") == "1":
            print("Nachname:", mrz_result.get("surname"))
            print("Vorname:", mrz_result.get("forename"))
            print("Geburtsdatum:", mrz_result.get("dateOfBirth"))
            print("Dokumentnummer:", mrz_result.get("documentNumber"))
            print("Staatsangehörigkeit:", mrz_result.get("nationality"))
            print("Gültig bis:", mrz_result.get("dateOfExpiry"))
        if not mrz_result["valid"]:
            return jsonify(success=True, verificationPassed=False, message=mrz_result["message"])
        if not (mrz_result.get("surname") and mrz_result.get("forename") and mrz_result.get("dateOfBirth") and mrz_result.get("nationality") == "DEU"):
            return jsonify(success=True, verificationPassed=False, message="Die Ausweisdaten konnten nicht vollständig geprüft werden.")
        address, _ = _extract_address_from_back_side(back_image)
        if not all(address.get(k) for k in ("strasse", "hausnummer", "plz", "ort")):
            return jsonify(success=True, verificationPassed=False, message="Die Anschrift konnte nicht vollständig erkannt werden. Bitte fotografieren Sie die Rückseite erneut.")
        area = _resolve_electoral_area_from_address(address)
        id_hash = document_hash(ID_HASH_SECRET, area["electionId"], mrz_result["documentNumber"])
        with _voting_lock:
            if verification_sessions.get(uid) is not session or time.monotonic() >= session["identityDeadline"]:
                return jsonify(success=False, message="Bitte starten Sie die Identifikation erneut."), 409
            session.update(ocr=True, face=False, liveness=False,
                           addressConfirmed=True, electoralAreaCandidate=area,
                           documentDigest=hashlib.sha256(front_bytes).digest(),
                           documentHash=id_hash)
        return jsonify(success=True, verificationPassed=True,
                       electoralArea=area, message="Ihr Ausweis wurde geprüft. Ihr Wahlkreis wurde ermittelt.")
    except LookupError:
        return jsonify(success=True, verificationPassed=False, message="Die Anschrift konnte keinem eindeutigen Wahlkreis zugeordnet werden. Bitte scannen Sie den Ausweis erneut.")
    except requests.RequestException:
        return jsonify(success=False, message="Der Adressdienst ist vorübergehend nicht erreichbar. Bitte versuchen Sie es erneut."), 502
    except Exception:
        app.logger.error("Ausweisprüfung fehlgeschlagen")
        return jsonify(success=False, message="Die Ausweisprüfung konnte nicht abgeschlossen werden. Bitte versuchen Sie es erneut."), 500


@app.route("/identity-document/confirm-address", methods=["POST"])
def confirm_identity_address():
    # Old clients must not restore an address-confirmation path.
    return jsonify(success=False, message="Bitte aktualisieren Sie die App. Die Wahlkreiszuordnung erfolgt automatisch."), 410


@app.route("/identity-document/electoral-area", methods=["GET"])
def get_identity_electoral_area():
    user = get_authenticated_user()
    if user is None:
        return jsonify(success=False, message="Bitte melden Sie sich erneut an."), 401
    grant = _active_voting_grant(user["uid"])
    if grant is None:
        return jsonify(success=False, code="VERIFICATION_REQUIRED", message="Bitte identifizieren Sie sich erneut, um zu wählen."), 403
    return jsonify(success=True, electoralArea=grant["area"], remainingSeconds=_remaining_seconds(grant))


# ============================================================
# LEGACY-OCR: EIN-BILD-VERFAHREN DEAKTIVIERT
# ============================================================

@app.route(
    "/ocr",
    methods=["POST"],
)
def ocr():
    """
    Das frühere Ein-Bild-Verfahren bleibt nur als klarer Hinweis
    bestehen. Für die Wahlverifikation ist ab jetzt zwingend die
    getrennte Vorder-/Rückseitenprüfung mit MRZ-Prüfziffern nötig.
    """
    user = get_authenticated_user()

    if user is None:
        return jsonify({
            "success": False,
            "message":
                "Benutzer ist nicht authentifiziert.",
        }), 401

    # Falls ein älterer Client bereits beide neuen Felder sendet,
    # kann er trotzdem dieselbe sichere Logik verwenden.
    if (
        "frontImage" in request.files
        and "backImage" in request.files
    ):
        return verify_identity_document()

    return jsonify({
        "success": False,
        "message": (
            "Die Ein-Bild-Ausweisprüfung wird nicht mehr verwendet. "
            "Bitte übertragen Sie Vorder- und Rückseite des deutschen "
            "Personalausweises getrennt."
        ),
    }), 400


# ============================================================
# FACE VERIFICATION
# ============================================================

@app.route(
    "/face-verify",
    methods=["POST"],
)
def face_verify():
    # Single-process prototype: prevent simultaneous face checks or challenge changes.
    with _voting_lock:
        return _face_verify_impl()


def _face_verify_impl():
    user = get_authenticated_user()


    if user is None:

        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Benutzer ist nicht authentifiziert."
        }), 401


    uid = user["uid"]


    session = (
        get_verification_session(
            uid
        )
    )


    if time.monotonic() >= session["identityDeadline"]:
        verification_sessions.pop(uid, None)
        return jsonify(success=False, faceMatch=False, message="Bitte wiederholen Sie die Ausweisprüfung."), 403
    # Every new face check invalidates the previous proof and challenge.
    session.update(face=False, liveness=False, padSelfie=False, padComplete=False)
    for key in ("livenessChallenge", "documentFeature", "selfieFeature"):
        session.pop(key, None)

    # Face Verification darf erst
    # nach erfolgreicher OCR erfolgen.

    if session["ocr"] is not True:

        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Die OCR-Prüfung wurde noch nicht erfolgreich abgeschlossen."
        }), 403

    if session.get("addressConfirmed") is not True:

        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Bitte wiederholen Sie die Ausweisprüfung."
        }), 403


    if (
        "documentImage"
        not in request.files
    ):

        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Kein Ausweisbild übertragen."
        }), 400


    if (
        "selfieImage"
        not in request.files
    ):

        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Kein Selfie übertragen."
        }), 400


    try:

        document_bytes = (
            request.files[
                "documentImage"
            ].read(12 * 1024 * 1024 + 1)
        )


        selfie_bytes = (
            request.files[
                "selfieImage"
            ].read(12 * 1024 * 1024 + 1)
        )


        if hashlib.sha256(document_bytes).digest() != session.get("documentDigest"):
            session["face"] = False
            return jsonify(success=False, faceMatch=False, message="Bitte verwenden Sie den zuvor geprüften Ausweis."), 403

        document_image = _bounded_face_image(document_bytes)
        selfie_image = _bounded_face_image(selfie_bytes)


        document_feature = (
            get_face_feature(
                document_image
            )
        )


        if document_feature is None:

            session["face"] = False
            session["liveness"] = False

            return jsonify({
                "success": False,
                "faceMatch": False,
                "message":
                    "Auf dem Ausweisdokument wurde kein Gesicht erkannt."
            }), 400


        # Passive PAD must examine the live camera image, NOT the printed ID.
        # Reuse the same detected face for PAD and SFace.
        selfie_face = detect_face(selfie_image)
        selfie_feature = None
        if selfie_face is not None:
            try:
                pad_result = check_live(selfie_image, selfie_face)
            except PadQualityError:
                pad_result = "uncertain"
            if pad_result == "suspected_spoof":
                verification_sessions.pop(uid, None)
                return jsonify(success=False, faceMatch=False, message="Die Lebendigkeit konnte nicht bestätigt werden. Bitte identifizieren Sie sich erneut."), 403
            if pad_result != "live":
                return jsonify(success=False, faceMatch=False, message="Die Aufnahme konnte nicht bestätigt werden. Bitte nehmen Sie ein neues Selfie bei guter Beleuchtung auf."), 400
            with _face_recognizer_lock:
                selfie_feature = face_recognizer.feature(face_recognizer.alignCrop(selfie_image, selfie_face))


        if selfie_feature is None:

            session["face"] = False
            session["liveness"] = False

            return jsonify({
                "success": False,
                "faceMatch": False,
                "message":
                    "Auf dem Selfie wurde kein Gesicht erkannt."
            }), 400


        with _face_recognizer_lock:
            similarity = (
                face_recognizer.match(
                    document_feature,
                    selfie_feature,
                    cv2.FaceRecognizerSF_FR_COSINE,
                )
            )


        threshold = FACE_MATCH_THRESHOLD


        face_match = (
            np.isfinite(similarity) and similarity >= threshold
        )


        session["face"] = (
            bool(face_match)
        )


        if face_match:
            session["padSelfie"] = True
            session["documentFeature"] = document_feature.copy()
            session["selfieFeature"] = selfie_feature.copy()
        else:
            session["liveness"] = False


        return jsonify({
            "success": True,

            "faceMatch":
                bool(face_match),

            "message": "Gesichtsvergleich erfolgreich." if face_match else "Die Gesichter konnten nicht eindeutig zugeordnet werden.",
        })


    except PadUnavailable:
        verification_sessions.pop(uid, None)
        app.logger.error("PAD-Modell nicht verfügbar; Identifikation abgelehnt")
        return jsonify(success=False, faceMatch=False, message="Die Sicherheitsprüfung ist derzeit nicht verfügbar. Bitte identifizieren Sie sich später erneut."), 503

    except Exception as e:

        session["face"] = False
        session["liveness"] = False


        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Der Gesichtsvergleich konnte nicht abgeschlossen werden.",
        }), 500


# ============================================================
# LIVENESS VERIFICATION
# ============================================================

# All pose decisions are made on the server. No client-supplied pose, score,
# success flag or photo batch is trusted. These are active challenge controls,
# NOT a certified presentation-attack detector or trusted camera attestation.
def _bounded_face_image(raw, max_bytes=12 * 1024 * 1024, max_pixels=20_000_000):
    if not raw or len(raw) > max_bytes:
        raise ValueError("Bildgröße nicht unterstützt")
    with Image.open(io.BytesIO(raw)) as header:
        if header.format not in ("JPEG", "PNG") or header.width * header.height > max_pixels:
            raise ValueError("Bildformat nicht unterstützt")
    return decode_image(raw)


def _liveness_session(uid):
    session = verification_sessions.get(uid)
    if session is None:
        return None
    if time.monotonic() >= session.get("identityDeadline", 0):
        verification_sessions.pop(uid, None)
        return None
    if not (session.get("ocr") is True and session.get("face") is True and session.get("padSelfie") is True
            and session.get("addressConfirmed") is True
            and isinstance(session.get("electoralAreaCandidate"), dict)
            and session.get("documentFeature") is not None
            and session.get("selfieFeature") is not None):
        return None
    return session


def _new_liveness_challenge(now):
    # Four turns, at least one in each direction; return to neutral between turns.
    while True:
        turns = [secrets.choice(("left", "right")) for _ in range(4)]
        if len(set(turns)) == 2:
            break
    poses = ["center"]
    for turn in turns:
        poses.extend((turn, "center"))
    return dict(id=secrets.token_urlsafe(24), nonce=secrets.token_urlsafe(24),
                poses=poses, index=0, stable=0, previous=None, baseline=None,
                deadline=now + LIVENESS_SECONDS, last=now, frames=0)


def _challenge_reply(challenge, feedback="hold"):
    return jsonify(success=True, challengeId=challenge["id"], nonce=challenge["nonce"],
                   pose=challenge["poses"][challenge["index"]],
                   step=challenge["index"], total=len(challenge["poses"]),
                   feedback=feedback, verificationCompleted=False)


def _pose_measurement(image, session):
    face = detect_face(image)
    if face is None:
        return None, "noFace"
    # All frames that count towards progress must pass passive PAD first.
    try:
        pad_result = check_live(image, face)
    except PadQualityError:
        return None, "padUncertain"
    if pad_result == "suspected_spoof":
        return None, "padSpoof"
    if pad_result != "live":
        return None, "padUncertain"
    # The same face detection supplies the geometry AND the SFace crop.
    with _face_recognizer_lock:
        feature = face_recognizer.feature(face_recognizer.alignCrop(image, face))
        scores = [face_recognizer.match(reference, feature, cv2.FaceRecognizerSF_FR_COSINE)
                  for reference in (session["documentFeature"], session["selfieFeature"])]
    if not all(np.isfinite(score) and score >= FACE_MATCH_THRESHOLD for score in scores):
        return None, "identityMismatch"
    # Nose displacement relative to eye midpoint, normalized by face width.
    direction = float((face[8] - (face[4] + face[6]) / 2.0) / face[2])
    if not np.isfinite(direction):
        return None, "noFace"
    return direction, "ok"


def _advance_pose(challenge, direction):
    pose = challenge["poses"][challenge["index"]]
    baseline = challenge["baseline"]
    if pose == "center":
        valid = abs(direction) <= 0.055 if baseline is None else abs(direction - baseline) <= 0.025
    else:
        delta = direction - baseline
        # For an unmirrored camera frame, the person's left is image-right.
        valid = delta >= 0.045 if pose == "left" else delta <= -0.045
    if not valid:
        challenge.update(stable=0, previous=None)
        return "turn"
    previous = challenge["previous"]
    challenge["stable"] = challenge["stable"] + 1 if previous is not None and abs(direction - previous) <= 0.025 else 1
    challenge["previous"] = direction
    if challenge["stable"] < 2:
        return "stable"
    if baseline is None:
        challenge["baseline"] = direction
    challenge["index"] += 1
    challenge.update(stable=0, previous=None)
    return "hold"


def _finish_liveness(uid, session):
    # Called only under the server lock after every fresh challenge step passes.
    electoral_area = session["electoralAreaCandidate"]
    if _liveness_session(uid) is not session or session.get("padComplete") is not True:
        return jsonify(success=False, message="Bitte identifizieren Sie sich erneut."), 403
    voter = db.collection("elections").document(electoral_area["electionId"]).collection("voters").document(uid).get()
    if voter.exists and (voter.to_dict() or {}).get("hasVoted") is True:
        verification_sessions.pop(uid, None)
        return jsonify(success=False, message="Sie haben bei dieser Wahl bereits abgestimmt."), 409
    used = db.collection("elections").document(electoral_area["electionId"]).collection("usedDocuments").document(session["documentHash"]).get()
    if used.exists:
        verification_sessions.pop(uid, None)
        return jsonify(success=False, code="DOCUMENT_ALREADY_USED", message="Dieser Ausweis wurde bereits verwendet."), 409
    user_ref = db.collection("users").document(uid)
    account = user_ref.get()
    if not account.exists or (account.to_dict() or {}).get("blocked") is True:
        verification_sessions.pop(uid, None)
        return jsonify(success=False, message="Dieses Benutzerkonto ist nicht zur Wahl freigegeben."), 403
    # Historical status only. Authorization never relies on this field.
    user_ref.set({"isVerified": True, "verifiedAt": firestore.SERVER_TIMESTAMP,
                  "verifiedAddress": firestore.DELETE_FIELD,
                  "addressVerifiedAt": firestore.DELETE_FIELD,
                  "verifiedElectoralArea": firestore.DELETE_FIELD,
                  "electoralAreaVerifiedAt": firestore.DELETE_FIELD}, merge=True)
    grant = {"area": dict(electoral_area), "deadline": time.monotonic() + VOTING_SECONDS,
             "documentHash": session["documentHash"]}
    voting_grants[uid] = grant
    verification_sessions.pop(uid, None)
    return jsonify(success=True, livenessPassed=True, verificationCompleted=True,
                   remainingSeconds=_remaining_seconds(grant), electoralArea=grant["area"])


@app.route("/liveness-start", methods=["POST"])
def liveness_start():
    user = get_authenticated_user()
    if user is None:
        return jsonify(success=False, message="Bitte melden Sie sich erneut an."), 401
    with _voting_lock:
        session = _liveness_session(user["uid"])
        if session is None:
            return jsonify(success=False, message="Bitte wiederholen Sie die Identifikation."), 403
        attempts = session.get("livenessAttempts", 0)
        if attempts >= LIVENESS_RETRIES:
            verification_sessions.pop(user["uid"], None)
            return jsonify(success=False, message="Bitte wiederholen Sie die vollständige Identifikation."), 429
        session["padComplete"] = False
        session["livenessAttempts"] = attempts + 1
        challenge = _new_liveness_challenge(time.monotonic())
        session["livenessChallenge"] = challenge
        return _challenge_reply(challenge)


@app.route("/liveness-frame", methods=["POST"])
def liveness_frame():
    user = get_authenticated_user()
    if user is None:
        return jsonify(success=False, message="Bitte melden Sie sich erneut an."), 401
    uid = user["uid"]
    # One worker/process: atomic validation, nonce consumption and progress.
    with _voting_lock:
        session = _liveness_session(uid)
        challenge = session.get("livenessChallenge") if session is not None else None
        if challenge is None:
            return jsonify(success=False, message="Bitte starten Sie die Lebendigkeitserkennung erneut."), 403
        now = time.monotonic()
        if now >= challenge["deadline"] or challenge["frames"] >= LIVENESS_MAX_FRAMES:
            session.pop("livenessChallenge", None)
            return jsonify(success=False, message="Prüfung abgelaufen. Bitte versuchen Sie es erneut."), 408
        if (request.form.get("challengeId") != challenge["id"] or
                request.form.get("nonce") != challenge["nonce"]):
            return jsonify(success=False, message="Ungültige oder bereits verwendete Aufnahme-Anfrage."), 409
        # Consume each nonce once, including unusable images.
        challenge["nonce"] = secrets.token_urlsafe(24)
        challenge["frames"] += 1
        if now - challenge["last"] < LIVENESS_MIN_INTERVAL:
            session.pop("livenessChallenge", None)
            return jsonify(success=False, message="Bitte starten Sie die Prüfung erneut."), 429
        challenge["last"] = now
        upload = request.files.get("image")
        if upload is None:
            session.pop("livenessChallenge", None)
            return jsonify(success=False, message="Kamerabild fehlt."), 400
        try:
            raw = upload.read(4 * 1024 * 1024 + 1)
            image = _bounded_face_image(raw, 4 * 1024 * 1024, 8_000_000)
            # Check decoded pixel equality, not just identical JPEG metadata.
            digest = hashlib.sha256(str(image.shape).encode() + image.tobytes()).digest()
            # Preserve hashes across retries in the same identification attempt.
            seen = session.setdefault("livenessSeen", set())
            if digest in seen:
                session.pop("livenessChallenge", None)
                return jsonify(success=False, message="Eine wiederverwendete Aufnahme wurde erkannt. Bitte starten Sie die Prüfung erneut."), 409
            seen.add(digest)
            direction, feedback = _pose_measurement(image, session)
            if feedback == "padSpoof":
                verification_sessions.pop(uid, None)
                return jsonify(success=False, message="Die Lebendigkeit konnte nicht bestätigt werden. Bitte identifizieren Sie sich erneut."), 403
            if feedback == "identityMismatch":
                verification_sessions.pop(uid, None)
                return jsonify(success=False, message="Das Gesicht konnte nicht bestätigt werden. Bitte identifizieren Sie sich erneut."), 403
            if direction is None:
                challenge.update(stable=0, previous=None)
                return _challenge_reply(challenge, feedback)
            feedback = _advance_pose(challenge, direction)
            if time.monotonic() >= challenge["deadline"] or _liveness_session(uid) is not session:
                session.pop("livenessChallenge", None)
                return jsonify(success=False, message="Prüfung abgelaufen. Bitte identifizieren Sie sich erneut."), 408
            if challenge["index"] == len(challenge["poses"]):
                session.pop("livenessChallenge", None)  # one-time completion
                session["padComplete"] = True
                return _finish_liveness(uid, session)
            return _challenge_reply(challenge, feedback)
        except PadUnavailable:
            verification_sessions.pop(uid, None)
            app.logger.error("PAD-Modell nicht verfügbar; Identifikation abgelehnt")
            return jsonify(success=False, message="Die Sicherheitsprüfung ist derzeit nicht verfügbar. Bitte identifizieren Sie sich später erneut."), 503
        except (ValueError, OSError, Image.DecompressionBombError):
            session.pop("livenessChallenge", None)
            return jsonify(success=False, message="Kamerabild konnte nicht gelesen werden."), 400
        except Exception:
            verification_sessions.pop(uid, None)
            app.logger.error("Liveness-Prüfung fehlgeschlagen")
            return jsonify(success=False, message="Prüfung konnte nicht abgeschlossen werden. Bitte identifizieren Sie sich erneut."), 500


@app.route("/liveness-pose", methods=["POST"])
@app.route("/liveness-verify", methods=["POST"])
def legacy_liveness_disabled():
    return jsonify(success=False, message="Bitte aktualisieren Sie die App. Die bisherige Lebendigkeitserkennung ist deaktiviert."), 410


# ============================================================
# VERIFICATION STATUS
# ============================================================

@app.route(
    "/verification-status",
    methods=["GET"],
)
def verification_status():
    user = get_authenticated_user()
    if user is None:
        return jsonify(success=False, message="Bitte melden Sie sich erneut an."), 401
    uid = user["uid"]
    grant = _active_voting_grant(uid)
    session = verification_sessions.get(uid, {})
    return jsonify(success=True, ocr=bool(grant or session.get("ocr")),
                   face=bool(grant or session.get("face")), liveness=grant is not None,
                   verificationCompleted=grant is not None,
                   remainingSeconds=_remaining_seconds(grant) if grant else 0)


# ============================================================
# SERVER STARTEN
# ============================================================

if __name__ == "__main__":

    app.run(
        host="127.0.0.1",
        port=5000,
        debug=False,
    )
