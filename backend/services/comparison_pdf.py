"""Restricted transport for original PDFs from the comparison dataset."""
import io
import ipaddress
import json
import socket
import time
from pathlib import Path
from urllib.parse import urljoin, urlsplit

import requests
from flask import Blueprint, current_app, jsonify, request, send_file

from services.comparison_sources import read_original

MAX_PDF_BYTES = 25 * 1024 * 1024


class PdfFetchError(Exception):
    def __init__(self, message, status=502):
        super().__init__(message)
        self.status = status


def _validate_public_url(url, expected_host):
    parts = urlsplit(url)
    if (parts.scheme != "https" or parts.hostname != expected_host
            or parts.username or parts.password or parts.port not in (None, 443)):
        raise PdfFetchError("Unsichere Weiterleitung der PDF-Quelle abgelehnt.")
    try:
        addresses = socket.getaddrinfo(parts.hostname, 443, type=socket.SOCK_STREAM)
    except OSError as exc:
        raise PdfFetchError("Der Quellenserver konnte nicht aufgelöst werden.") from exc
    if not addresses or any(
        not ipaddress.ip_address(address[4][0]).is_global for address in addresses
    ):
        raise PdfFetchError("Nicht öffentliche Netzwerkadresse abgelehnt.")


def _fetch_pdf(url):
    host = urlsplit(url).hostname
    deadline = time.monotonic() + 35
    for _ in range(4):
        _validate_public_url(url, host)
        if time.monotonic() >= deadline:
            raise PdfFetchError("Zeitüberschreitung beim Laden der Originalquelle.", 504)
        with requests.get(
            url, stream=True, allow_redirects=False, timeout=(5, 12),
            headers={"Accept": "application/pdf", "User-Agent": "WahlApp-PDF/1.0"},
        ) as upstream:
            if upstream.status_code in (301, 302, 303, 307, 308):
                location = upstream.headers.get("Location")
                if not location:
                    raise PdfFetchError("Die Originalquelle liefert eine ungültige Weiterleitung.")
                # Only HTTPS redirects on the SAME trusted host; revalidate each hop.
                url = urljoin(url, location)
                continue
            if upstream.status_code != 200:
                raise PdfFetchError(
                    f"Die Originalquelle antwortet mit HTTP {upstream.status_code}."
                )
            mime = upstream.headers.get("Content-Type", "").split(";")[0].lower().strip()
            if mime not in ("application/pdf", "application/octet-stream"):
                raise PdfFetchError("Die Originalquelle liefert kein PDF, sondern eine Webseite oder einen anderen Dateityp.", 415)
            length = upstream.headers.get("Content-Length")
            if length and length.isdigit() and int(length) > MAX_PDF_BYTES:
                raise PdfFetchError("Das PDF überschreitet die erlaubten 25 MB.", 413)
            payload = bytearray()
            for chunk in upstream.iter_content(64 * 1024):
                payload.extend(chunk)
                if len(payload) > MAX_PDF_BYTES:
                    raise PdfFetchError("Das PDF überschreitet die erlaubten 25 MB.", 413)
                if time.monotonic() >= deadline:
                    raise PdfFetchError("Zeitüberschreitung beim Laden der Originalquelle.", 504)
            if not payload.startswith(b"%PDF-"):
                raise PdfFetchError("Die Originalquelle enthält keine gültige PDF-Datei.", 415)
            return bytes(payload)
    raise PdfFetchError("Zu viele Weiterleitungen der Originalquelle.")


def create_comparison_pdf_blueprint(dataset_path=None):
    # The client cannot supply arbitrary destinations: exact, server-owned URLs only.
    path = Path(dataset_path) if dataset_path else (
        Path(__file__).resolve().parents[2] / "assets/data/party_comparison_2025.json"
    )
    with path.open(encoding="utf-8") as handle:
        data = json.load(handle)
    allowed_urls = frozenset(
        [source["url"] for source in data["sources"]]
        + [excerpt["sourceUrl"] for excerpt in data["excerpts"] if excerpt.get("sourceUrl")]
    )
    blueprint = Blueprint("comparison_pdf", __name__)

    @blueprint.get("/comparison/pdf")
    def comparison_pdf():
        url = request.args.get("url", "")
        if url not in allowed_urls:
            return jsonify(message="Diese URL ist keine freigegebene Originalquelle."), 403
        if not urlsplit(url).path.lower().endswith(".pdf"):
            return jsonify(message="Diese Originalquelle ist eine Webseite und kein PDF."), 415
        try:
            original = read_original(url)
            if original is not None and original[0]["kind"] == "pdf":
                payload = original[1]
            else:
                payload = _fetch_pdf(url)
        except requests.Timeout:
            return jsonify(message="Zeitüberschreitung beim Quellenserver."), 504
        except requests.RequestException:
            current_app.logger.warning("PDF source connection failed: %s", url, exc_info=True)
            return jsonify(message="Verbindung zur Originalquelle fehlgeschlagen."), 502
        except PdfFetchError as exc:
            current_app.logger.warning("PDF source rejected: %s: %s", url, exc)
            return jsonify(message=str(exc)), exc.status
        except (ValueError, OSError):
            return jsonify(message="Die gespeicherte Original-PDF-Datei ist nicht verfügbar oder beschädigt."), 503
        response = send_file(
            io.BytesIO(payload), mimetype="application/pdf",
            download_name="original.pdf", as_attachment=False, max_age=600,
        )
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    return blueprint
