from flask import Flask, request, jsonify
from flask_cors import CORS

from PIL import Image

import pytesseract
import io
import re
import os
import requests

import cv2
import numpy as np

import firebase_admin
from services.encrypted_vote_submission_service import (
    EncryptedVoteSubmissionService,
)
from firebase_admin import credentials
from firebase_admin import auth
from firebase_admin import firestore

from services.comparison_pdf import create_comparison_pdf_blueprint
from services.comparison_sources import create_comparison_sources_blueprint
from services.wahlkreis_service import WahlkreisService
from services.candidate_service import CandidateService
from services.party_list_service import PartyListService
from services.results_service import ResultsService
from services.election_crypto_service import ElectionCryptoService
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
election_crypto_service = ElectionCryptoService(db=db)

# ============================================================
# STIMMEN SPEICHERN
# ============================================================

vote_submission_service = VoteSubmissionService(
    db=db,
    vote_validation_service=vote_validation_service,
)

encrypted_vote_submission_service = (
    EncryptedVoteSubmissionService(
        db=db,
        vote_validation_service=vote_validation_service,
        election_crypto_service=election_crypto_service,
    )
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


def get_verification_session(uid):

    if uid not in verification_sessions:

        verification_sessions[uid] = {
            "ocr": False,
            "face": False,
            "liveness": False,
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

def extract_identity_data(text):

    surname = None
    forename = None
    date_of_birth = None
    nationality = None

    lines = [
        line.strip()
        for line in text.splitlines()
        if line.strip()
    ]


    # ========================================================
    # NAME UND VORNAME
    # ========================================================

    for index, line in enumerate(lines):

        upper_line = line.upper()

        if (
            "NAMEN" in upper_line
            and "VORNAMEN" in upper_line
        ):

            if index + 1 < len(lines):
                surname = lines[
                    index + 1
                ]

            if index + 2 < len(lines):
                forename = lines[
                    index + 2
                ]

            break


    # ========================================================
    # GEBURTSDATUM
    # ========================================================

    date_pattern = re.compile(
        r"\b(\d{2})[\s.\-/](\d{2})[\s.\-/](\d{4})\b"
    )
    

    for line in lines:

        match = date_pattern.search(
            line
        )

        if match:

            day, month, year = (
                match.groups()
            )

            try:

                year_number = int(
                    year
                )

                if (
                    1900
                    <= year_number
                    <= 2100
                ):

                    date_of_birth = (
                        f"{day}.{month}.{year}"
                    )

                    break

            except ValueError:
                pass


    # ========================================================
    # NATIONALITÄT
    # ========================================================

    nationality_pattern = re.compile(
        r"\b(SYR|DEU|TUR|IRQ|AFG|UKR)\b",
        re.IGNORECASE,
    )

    for line in lines:

        match = nationality_pattern.search(
            line
        )

        if match:

            nationality = (
                match.group(1).upper()
            )

            break


    return {
        "surname": surname,
        "forename": forename,
        "dateOfBirth": date_of_birth,
        "nationality": nationality,
    }






def extract_address_data(text):
    """
    Erkennt die Anschrift aus dem OCR-Text.

    Beispiele:
        4. ANSCHRIFT/ADDRESS
        44801 BOCHUM
        KOLLEGSTR:. 2

        KOLLEGSTR.) 2
    """

    lines = [
        re.sub(r"\s+", " ", line).strip()
        for line in text.splitlines()
        if line.strip()
    ]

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
        r"\b(?P<plz>\d{5})\s+"
        r"(?P<ort>[A-Za-zÄÖÜäöüß]+)\b",
        re.IGNORECASE,
    )

    # Straßenendungen gezielt erkennen.
    street_pattern = re.compile(
        r"(?P<strasse>"
        r"[A-Za-zÄÖÜäöüßİı][A-Za-zÄÖÜäöüßİı-]*"
        r"(?:STRASSE|STRAßE|STR|WEG|PLATZ|ALLEE|"
        r"GASSE|RING|DAMM|UFER|STEIG)"
        r")"
        r"[.,:;)\]'\s]*"
        r"(?P<hausnummer>\d{1,4}[a-zA-Z]?"
        r"(?:\s*[-/]\s*\d{1,4}[a-zA-Z]?)?)"
        r"\s*$",
        re.IGNORECASE,
    )

    # Bekannte Beschriftungen und Behördenangaben ausschließen.
    forbidden_pattern = re.compile(
        r"ANSCHRIFT|ADDRESS|ADRESSE|"
        r"AUSSTELLUNGSDATUM|BEHÖRDE|AUTHORITY|"
        r"GEBURTSORT|PLACE OF BIRTH|"
        r"WILLY.BRANDT",
        re.IGNORECASE,
    )

    for index, line in enumerate(lines):

        label_match = label_pattern.search(line)

        if not label_match:
            continue

        nearby = [
            line[label_match.end():].strip(" /:;,-")
        ]

        nearby.extend(lines[index + 1:index + 8])

        for entry in nearby:

            postal_match = postal_pattern.search(entry)

            if postal_match and address["plz"] is None:
                address["plz"] = postal_match.group("plz")
                address["ort"] = postal_match.group("ort")

            # Suche nach Straßenname und Hausnummer.
            street_match = street_pattern.search(entry)

            if not street_match:
                continue

            street_name = street_match.group("strasse").strip()
            house_number = street_match.group("hausnummer").strip()

            if forbidden_pattern.search(street_name):
                continue

            address["strasse"] = street_name
            address["hausnummer"] = house_number

            if all(address.values()):
                return address

        break

    return address


def extract_address_from_image(image):

    from PIL import ImageOps, ImageEnhance
    from collections import Counter

    image = ImageOps.exif_transpose(image).convert("RGB")
    width, height = image.size

    result_address = {
        "strasse": None,
        "hausnummer": None,
        "plz": None,
        "ort": None,
    }

    # Bei zwei übereinanderliegenden Ausweisseiten:
    # nur die untere Rückseite untersuchen.
    if height > width * 1.15:
        region = image.crop(
            (0, int(height * 0.48), width, height)
        )
    else:
        region = image

    scale = max(
        2,
        min(5, int(2200 / max(region.width, 1)))
    )

    enlarged = region.resize(
        (
            region.width * scale,
            region.height * scale,
        )
    )

    gray = ImageOps.grayscale(enlarged)
    contrast = ImageOps.autocontrast(gray)

    sharp = ImageEnhance.Sharpness(
        contrast
    ).enhance(1.8)

    variants = [
        enlarged,
        contrast,
        sharp,
    ]

    results = []

    for variant_number, variant in enumerate(variants):
        for psm in (6, 11):

            candidate_text = pytesseract.image_to_string(
                variant,
                lang="deu",
                config=f"--psm {psm}",
            )

            candidate = extract_address_data(
                candidate_text
            )

            # Diagnose: Nur den Anschrift-Bereich ausgeben.
            lines = candidate_text.splitlines()

            for index, line in enumerate(lines):
                if re.search(
                    r"ANSCHRIFT|ADDRESS|ADRESSE",
                    line,
                    re.IGNORECASE,
                ):
                    print(
                        "\nOCR-VARIANTE:",
                        variant_number,
                        "PSM:",
                        psm,
                    )

                    print("ANSCHRIFT-BEREICH:")

                    for address_line in lines[index:index + 7]:
                        print(address_line)

                    break

            print(
                "OCR ADRESS-ERGEBNIS:",
                candidate
            )

            if any(candidate.values()):
                results.append(candidate)

    if not results:
        return result_address

    postal_candidates = Counter(
        (item["plz"], item["ort"])
        for item in results
        if item["plz"] and item["ort"]
    )

    if postal_candidates:
        (plz, ort), _ = postal_candidates.most_common(1)[0]
        result_address["plz"] = plz
        result_address["ort"] = ort

    street_candidates = Counter(
        (
            item["strasse"].strip().casefold(),
            item["hausnummer"],
        )
        for item in results
        if item["strasse"] and item["hausnummer"]
    )

    if street_candidates:
        (street_name, number), count = (
            street_candidates.most_common(1)[0]
        )

        print(
            "BESTE STRASSE:",
            street_name,
            "HAUSNUMMER:",
            number,
            "TREFFER:",
            count,
        )

        if count >= 2:
            result_address["strasse"] = street_name
            result_address["hausnummer"] = number

    print("ENDGÜLTIGE OCR-ADRESSE:", result_address)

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
        is not None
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

def detect_face(image):

    height, width = (
        image.shape[:2]
    )

    face_detector.setInputSize(
        (width, height)
    )

    _, faces = face_detector.detect(
        image
    )

    if (
        faces is None
        or len(faces) == 0
    ):

        return None

    best_face = max(
        faces,
        key=lambda face: face[-1],
    )

    return best_face


# ============================================================
# FACE FEATURE
# ============================================================

def get_face_feature(image):

    face = detect_face(
        image
    )

    if face is None:
        return None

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
                "message":
                    "Keine Adressdaten wurden übertragen.",
            }), 400


        strasse = (
            data.get("strasse", "")
            .strip()
        )

        hausnummer = (
            data.get("hausnummer", "")
            .strip()
        )

        plz = (
            data.get("plz", "")
            .strip()
        )

        ort = (
            data.get("ort", "")
            .strip()
        )


        if (
            not strasse
            or not hausnummer
            or not plz
            or not ort
        ):

            return jsonify({
                "success": False,
                "message":
                    "Bitte geben Sie Straße, Hausnummer, Postleitzahl und Ort an.",
            }), 400


        # ====================================================
        # ADRESSE MIT NOMINATIM SUCHEN
        # ====================================================

        params = {
            "street":
                f"{hausnummer} {strasse}",

            "postalcode":
                plz,

            "city":
                ort,

            "country":
                "Germany",

            "format":
                "jsonv2",

            "limit":
                1,

            "addressdetails":
                1,
        }


        headers = {
            "User-Agent":
                "WahlApp-University-Project/1.0",

            "Accept-Language":
                "de",
        }


        response = requests.get(
            "https://nominatim.openstreetmap.org/search",
            params=params,
            headers=headers,
            timeout=10,
        )

        response.raise_for_status()

        results = response.json()


        if len(results) == 0:

            return jsonify({
                "success": False,
                "message":
                    "Die Adresse wurde nicht gefunden.",
            }), 404


        result = results[0]


        latitude = float(
            result["lat"]
        )

        longitude = float(
            result["lon"]
        )


        # ====================================================
        # OFFIZIELLEN WAHLKREIS BESTIMMEN
        # ====================================================

        wahlkreis = (
            wahlkreis_service.find_wahlkreis(
                latitude,
                longitude,
            )
        )


        if wahlkreis is None:

            return jsonify({
                "success": False,
                "message":
                    "Für diese Adresse konnte kein Bundestagswahlkreis gefunden werden.",
            }), 404


        return jsonify({
            "success": True,

            "latitude":
                latitude,

            "longitude":
                longitude,

            "displayName":
                result["display_name"],

            "wahlkreis":
                wahlkreis,
        })


    except requests.RequestException as e:

        print(
            "Geocoding Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Der Adressdienst ist momentan nicht erreichbar.",
        }), 502


    except Exception as e:
        import traceback
        traceback.print_exc()


        print(
            "Wahlkreis Fehler:",
            e,
        )

        return jsonify({
            "success": False,
            "message":
                "Bei der Wahlkreisermittlung ist ein Fehler aufgetreten.",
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

    try:

        data = (
            request.get_json(
                silent=True
            )
            or {}
        )

        result = (
            vote_validation_service
            .validate_vote(
                election_id=election_id,
                wahlkreis_nummer=data.get(
                    "wahlkreis"
                ),
                bundesland=data.get(
                    "bundesland"
                ),
                first_vote_candidacy_id=data.get(
                    "firstVoteCandidacyId"
                ),
                second_vote_party_id=data.get(
                    "secondVotePartyId"
                ),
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

        result = (
            vote_submission_service
            .submit_vote(
                uid=user["uid"],
                election_id=election_id,
                wahlkreis_nummer=data.get(
                    "wahlkreis"
                ),
                bundesland=data.get(
                    "bundesland"
                ),
                first_vote_candidacy_id=data.get(
                    "firstVoteCandidacyId"
                ),
                second_vote_party_id=data.get(
                    "secondVotePartyId"
                ),
            )
        )

        return jsonify({
            "success": True,
            **result,
        })

    except AlreadyVotedError as e:

        return jsonify({
            "success": False,
            "saved": False,
            "message": str(e),
        }), 409

    except UserNotAllowedError as e:

        return jsonify({
            "success": False,
            "saved": False,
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

        return jsonify({
            "success": True,
            "electionId": election_id,
            "blocked":
                user_data.get("blocked") is True,
            "isVerified":
                user_data.get("isVerified") is True,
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
# OCR
# ============================================================

@app.route(
    "/ocr",
    methods=["POST"],
)
def ocr():

    # Firebase Benutzer prüfen.
    user = get_authenticated_user()

    if user is None:

        return jsonify({
            "success": False,
            "message":
                "Benutzer ist nicht authentifiziert."
        }), 401


    uid = user["uid"]


    if "image" not in request.files:

        return jsonify({
            "success": False,
            "message":
                "Kein Bild wurde übertragen."
        }), 400


    image_file = request.files[
        "image"
    ]


    if image_file.filename == "":

        return jsonify({
            "success": False,
            "message":
                "Keine Datei ausgewählt."
        }), 400


    try:

        image_bytes = (
            image_file.read()
        )


        image = Image.open(
            io.BytesIO(
                image_bytes
            )
        )


        text = (
            pytesseract
            .image_to_string(
                image,
                lang="deu",
            )
        )


        identity_data = (
            extract_identity_data(
                text
            )
        )


        verification_passed = (
            check_required_identity_data(
                identity_data
            )
        )


        address_data = extract_address_from_image(image)
        address_complete = all(address_data.values())

        # Store only a provisional OCR address. Do not treat it as verified.
        db.collection("users").document(uid).set({
            "ocrAddressCandidate": address_data if address_complete else None,
            "ocrAddressConfirmed": False,
        }, merge=True)

        session = (
            get_verification_session(
                uid
            )
        )


        session["ocr"] = (
            verification_passed
        )


        if not verification_passed:

            session["face"] = False
            session["liveness"] = False


        return jsonify({
            "success": True,

            "verificationPassed":
                verification_passed,

            "data":
                identity_data,

            "rawText":
                text,
            "address": address_data,
            "addressComplete": address_complete,
        })


    except Exception as e:

        return jsonify({
            "success": False,
            "message":
                str(e),
        }), 500


# ============================================================
# FACE VERIFICATION
# ============================================================

@app.route(
    "/face-verify",
    methods=["POST"],
)
def face_verify():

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


    # Face Verification darf erst
    # nach erfolgreicher OCR erfolgen.

    if session["ocr"] is not True:

        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                "Die OCR-Prüfung wurde noch nicht erfolgreich abgeschlossen."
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
            ].read()
        )


        selfie_bytes = (
            request.files[
                "selfieImage"
            ].read()
        )


        document_image = (
            decode_image(
                document_bytes
            )
        )


        selfie_image = (
            decode_image(
                selfie_bytes
            )
        )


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


        selfie_feature = (
            get_face_feature(
                selfie_image
            )
        )


        if selfie_feature is None:

            session["face"] = False
            session["liveness"] = False

            return jsonify({
                "success": False,
                "faceMatch": False,
                "message":
                    "Auf dem Selfie wurde kein Gesicht erkannt."
            }), 400


        similarity = (
            face_recognizer.match(
                document_feature,
                selfie_feature,
                cv2.FaceRecognizerSF_FR_COSINE,
            )
        )


        threshold = 0.363


        face_match = (
            similarity
            >= threshold
        )


        session["face"] = (
            bool(face_match)
        )


        if not face_match:
            session["liveness"] = False


        return jsonify({
            "success": True,

            "faceMatch":
                bool(face_match),

            "similarity":
                round(
                    float(
                        similarity
                    ),
                    4,
                ),

            "threshold":
                threshold,
        })


    except Exception as e:

        session["face"] = False
        session["liveness"] = False


        return jsonify({
            "success": False,
            "faceMatch": False,
            "message":
                str(e),
        }), 500


# ============================================================
# LIVENESS VERIFICATION
# ============================================================

@app.route(
    "/liveness-verify",
    methods=["POST"],
)
def liveness_verify():

    user = get_authenticated_user()


    if user is None:

        return jsonify({
            "success": False,
            "livenessPassed": False,
            "message":
                "Benutzer ist nicht authentifiziert."
        }), 401


    uid = user["uid"]


    session = (
        get_verification_session(
            uid
        )
    )


    if (
        session["ocr"] is not True
        or session["face"] is not True
    ):

        return jsonify({
            "success": False,
            "livenessPassed": False,
            "message":
                "OCR und Gesichtsvergleich müssen zuerst erfolgreich abgeschlossen werden."
        }), 403


    required_images = [
        "frontImage",
        "leftImage",
        "rightImage",
    ]


    for image_name in required_images:

        if (
            image_name
            not in request.files
        ):

            return jsonify({
                "success": False,

                "livenessPassed":
                    False,

                "message":
                    f"{image_name} fehlt."
            }), 400


    try:

        front_bytes = (
            request.files[
                "frontImage"
            ].read()
        )


        left_bytes = (
            request.files[
                "leftImage"
            ].read()
        )


        right_bytes = (
            request.files[
                "rightImage"
            ].read()
        )


        front_image = (
            decode_image(
                front_bytes
            )
        )


        left_image = (
            decode_image(
                left_bytes
            )
        )


        right_image = (
            decode_image(
                right_bytes
            )
        )


        front_direction = (
            calculate_head_direction(
                front_image
            )
        )


        left_direction = (
            calculate_head_direction(
                left_image
            )
        )


        right_direction = (
            calculate_head_direction(
                right_image
            )
        )


        if (
            front_direction is None
            or left_direction is None
            or right_direction is None
        ):

            session["liveness"] = False


            return jsonify({
                "success": False,

                "livenessPassed":
                    False,

                "message":
                    "In mindestens einer Aufnahme wurde kein Gesicht erkannt."
            }), 400


        left_difference = (
            left_direction
            - front_direction
        )


        right_difference = (
            right_direction
            - front_direction
        )


        movement_threshold = 0.03


        opposite_directions = (
            left_difference
            * right_difference
        ) < 0


        enough_left_movement = (
            abs(
                left_difference
            )
            >= movement_threshold
        )


        enough_right_movement = (
            abs(
                right_difference
            )
            >= movement_threshold
        )


        liveness_passed = (
            opposite_directions
            and enough_left_movement
            and enough_right_movement
        )


        session["liveness"] = (
            bool(
                liveness_passed
            )
        )


        # ====================================================
        # ALLE PRÜFUNGEN ERFOLGREICH
        # ====================================================

        verification_completed = (
            session["ocr"] is True
            and session["face"] is True
            and session["liveness"] is True
        )


        if verification_completed:

            user_ref = (
                db.collection(
                    "users"
                )
                .document(
                    uid
                )
            )


            user_ref.update({
                "isVerified":
                    True,

                "verifiedAt":
                    firestore.SERVER_TIMESTAMP,
            })


        return jsonify({
            "success":
                True,

            "livenessPassed":
                bool(
                    liveness_passed
                ),

            "verificationCompleted":
                verification_completed,

            "values": {

                "front":
                    round(
                        front_direction,
                        4,
                    ),

                "left":
                    round(
                        left_direction,
                        4,
                    ),

                "right":
                    round(
                        right_direction,
                        4,
                    ),
            },

            "movement": {

                "left":
                    round(
                        left_difference,
                        4,
                    ),

                "right":
                    round(
                        right_difference,
                        4,
                    ),
            },

            "threshold":
                movement_threshold,
        })


    except Exception as e:

        session["liveness"] = False


        return jsonify({
            "success": False,

            "livenessPassed":
                False,

            "message":
                str(e),
        }), 500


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

        return jsonify({
            "success": False,
            "message":
                "Benutzer ist nicht authentifiziert."
        }), 401


    uid = user["uid"]


    session = (
        get_verification_session(
            uid
        )
    )


    return jsonify({
        "success":
            True,

        "ocr":
            session["ocr"],

        "face":
            session["face"],

        "liveness":
            session["liveness"],

        "verificationCompleted": (
            session["ocr"]
            and session["face"]
            and session["liveness"]
        ),
    })
# ============================================================
# ÖFFENTLICHER WAHLSCHLÜSSEL
# ============================================================

@app.route(
    "/elections/<election_id>/public-key",
    methods=["GET"],
)
def get_election_public_key(election_id):

    try:
        public_key = election_crypto_service.get_public_key(
            election_id
        )

        if public_key is None:
            return jsonify({
                "success": False,
                "message": "Kein öffentlicher Wahlschlüssel vorhanden."
            }), 404

        return jsonify({
            "success": True,
            "electionId": election_id,
            "publicKey": {
                "p": public_key["p"],
                "q": public_key["q"],
                "g": public_key["g"],
                "y": public_key["y"],
                "algorithm": public_key["algorithm"],
                "keySize": public_key["keySize"],
            }
        })

    except Exception:
        app.logger.exception("Public-Key Fehler")

        return jsonify({
            "success": False,
            "message": "Wahlschlüssel konnte nicht geladen werden."
        }), 500

# ============================================================
# VERSCHLÜSSELTE TESTWAHL
# ============================================================

ENCRYPTED_TEST_ELECTION_ID = "btw_2025_test"


# ============================================================
# FESTE WAHLKONFIGURATION LADEN
# ============================================================

@app.route(
    "/elections/<election_id>/ballot-configuration",
    methods=["GET"],
)
def get_encrypted_ballot_configuration(election_id):

    if election_id != ENCRYPTED_TEST_ELECTION_ID:
        return jsonify({
            "success": False,
            "message": "Unbekannte Testwahl.",
        }), 404

    try:

        wahlkreis_nummer = int(
            request.args.get("wahlkreis", "")
        )

        bundesland = request.args.get(
            "bundesland", ""
        )

        configuration = (
            encrypted_vote_submission_service
            .get_ballot_configuration(
                election_id=election_id,
                wahlkreis_nummer=wahlkreis_nummer,
                bundesland=bundesland,
            )
        )

        return jsonify({
            "success": True,
            "configuration": configuration,
        })

    except (ValueError, TypeError) as e:

        return jsonify({
            "success": False,
            "message": str(e),
        }), 400

    except Exception:

        app.logger.error(
            "Wahlkonfiguration konnte nicht geladen werden."
        )

        return jsonify({
            "success": False,
            "message": "Interner Serverfehler.",
        }), 500


# ============================================================
# WAHLBERECHTIGUNG PRÜFEN
# ============================================================

@app.route(
    "/elections/<election_id>/eligibility",
    methods=["GET"],
)
def encrypted_voter_eligibility(election_id):

    if election_id != ENCRYPTED_TEST_ELECTION_ID:
        return jsonify({
            "success": False,
            "message": "Unbekannte Testwahl.",
        }), 404

    user = get_authenticated_user()

    if user is None:

        return jsonify({
            "success": False,
            "message": "Nicht authentifiziert.",
        }), 401

    try:

        uid = user["uid"]

        user_snapshot = (
            db.collection("users")
            .document(uid)
            .get()
        )

        election_ref = (
            db.collection("elections")
            .document(election_id)
        )

        voter_snapshot = (
            election_ref.collection("voters")
            .document(uid)
            .get()
        )

        settings_snapshot = (
            election_ref.collection("settings")
            .document("encrypted_voting")
            .get()
        )

        user_data = user_snapshot.to_dict() or {}
        voter_data = voter_snapshot.to_dict() or {}
        settings = settings_snapshot.to_dict() or {}

        verified = user_data.get("isVerified") is True
        blocked = user_data.get("blocked") is True
        eligible = voter_data.get("eligible") is True
        has_voted = voter_data.get("hasVoted") is True
        is_open = settings.get("isOpen") is True

        frozen = (
            settings.get("configurationFrozen") is True
        )

        can_vote = (
            user_snapshot.exists
            and voter_snapshot.exists
            and verified
            and not blocked
            and eligible
            and not has_voted
            and is_open
            and frozen
        )

        return jsonify({
            "success": True,
            "electionId": election_id,
            "isVerified": verified,
            "blocked": blocked,
            "eligible": eligible,
            "hasVoted": has_voted,
            "isOpen": is_open,
            "configurationFrozen": frozen,
            "canVote": can_vote,
            "wahlkreis": voter_data.get("wahlkreisNummer"),
            "bundesland": voter_data.get("bundesland"),
        })

    except Exception:

        app.logger.error(
            "Wahlberechtigung konnte nicht geprüft werden."
        )

        return jsonify({
            "success": False,
            "message": "Interner Serverfehler.",
        }), 500


# ============================================================
# VERSCHLÜSSELTE STIMME SPEICHERN
# ============================================================

@app.route(
    "/elections/<election_id>/encrypted-vote",
    methods=["POST"],
)
def submit_encrypted_vote(election_id):

    if election_id != ENCRYPTED_TEST_ELECTION_ID:
        return jsonify({
            "success": False,
            "saved": False,
            "message": "Unbekannte Testwahl.",
        }), 404

    user = get_authenticated_user()

    if user is None:

        return jsonify({
            "success": False,
            "saved": False,
            "message": "Nicht authentifiziert.",
        }), 401

    try:

        data = request.get_json(silent=True)

        if not isinstance(data, dict):
            raise ValueError("Ungültige Anfrage.")

        required_fields = {
            "wahlkreis",
            "bundesland",
            "firstVote",
            "secondVote",
        }

        if set(data.keys()) != required_fields:
            raise ValueError(
                "Ungültige Stimmzettelstruktur."
            )

        if type(data["wahlkreis"]) is not int:
            raise ValueError("Ungültiger Wahlkreis.")

        if not isinstance(data["bundesland"], str):
            raise ValueError("Ungültiges Bundesland.")

        result = (
            encrypted_vote_submission_service
            .submit_encrypted_vote(
                uid=user["uid"],
                election_id=election_id,
                wahlkreis_nummer=data["wahlkreis"],
                bundesland=data["bundesland"],
                first_vote=data["firstVote"],
                second_vote=data["secondVote"],
            )
        )

        return jsonify({
            "success": True,
            **result,
        })

    except AlreadyVotedError as e:

        return jsonify({
            "success": False,
            "saved": False,
            "message": str(e),
        }), 409

    except UserNotAllowedError as e:

        return jsonify({
            "success": False,
            "saved": False,
            "message": str(e),
        }), 403

    except (ValueError, TypeError) as e:

        return jsonify({
            "success": False,
            "saved": False,
            "message": str(e),
        }), 400

    except Exception:

        app.logger.error(
            "Verschlüsselte Stimmabgabe fehlgeschlagen."
        )

        return jsonify({
            "success": False,
            "saved": False,
            "message": "Interner Serverfehler.",
        }), 500

# ============================================================
# SERVER STARTEN
# ============================================================

if __name__ == "__main__":

    app.run(
        host="0.0.0.0",
        port=5000,
        debug=True,
    )
