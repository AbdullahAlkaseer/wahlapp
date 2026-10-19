import json
import os
import socket
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

import requests
from flask import Flask
from flask_cors import CORS

from services.comparison_pdf import (
    MAX_PDF_BYTES, PdfFetchError, _validate_public_url,
    create_comparison_pdf_blueprint,
)

DATA = Path(__file__).resolve().parents[1] / "assets/data/party_comparison_2025.json"
with DATA.open(encoding="utf-8") as handle:
    DATASET = json.load(handle)
SPD = next(s["url"] for s in DATASET["sources"] if s["id"] == "spd")
HTML = next(s["url"] for s in DATASET["sources"] if s["id"] == "fdp")
PDF = b"%PDF-1.7\nrestricted-proxy-test"


def upstream(status=200, payload=PDF, headers=None):
    response = MagicMock()
    response.__enter__.return_value = response
    response.status_code = status
    response.headers = headers or {"Content-Type": "application/pdf"}
    response.iter_content.return_value = [payload]
    return response


class ComparisonPdfTest(unittest.TestCase):
    def setUp(self):
        # Exercise upstream failures even when checked originals are installed.
        original = patch('services.comparison_pdf.read_original', return_value=None)
        original.start()
        self.addCleanup(original.stop)
        app = Flask(__name__)
        CORS(app)
        app.register_blueprint(create_comparison_pdf_blueprint(DATA))
        self.client = app.test_client()

    def get(self, url=SPD):
        return self.client.get(
            "/comparison/pdf", query_string={"url": url},
            headers={"Origin": "http://localhost:5555"},
        )

    @patch("services.comparison_pdf.requests.get")
    def test_unknown_and_private_urls_never_make_requests(self, get):
        for url in ("https://example.com/a.pdf", "http://127.0.0.1:5000/",
                    SPD + "?destination=http://169.254.169.254/"):
            self.assertEqual(self.get(url).status_code, 403)
        get.assert_not_called()

    @patch("services.comparison_pdf.requests.get")
    def test_html_source_is_not_forwarded(self, get):
        self.assertEqual(self.get(HTML).status_code, 415)
        get.assert_not_called()

    @patch("services.comparison_pdf._validate_public_url")
    @patch("services.comparison_pdf.requests.get")
    def test_pdf_bytes_cors_and_headers(self, get, validate):
        get.return_value = upstream()
        response = self.get()
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, PDF)
        self.assertEqual(response.mimetype, "application/pdf")
        self.assertEqual(response.headers["Access-Control-Allow-Origin"], "http://localhost:5555")
        self.assertEqual(response.headers["X-Content-Type-Options"], "nosniff")
        self.assertFalse(get.call_args.kwargs["allow_redirects"])

    @patch("services.comparison_pdf._validate_public_url")
    @patch("services.comparison_pdf.requests.get")
    def test_upstream_http_status_remains_visible(self, get, validate):
        for status in (403, 404):
            get.return_value = upstream(status=status)
            response = self.get()
            self.assertEqual(response.status_code, 502)
            self.assertIn(f"HTTP {status}", response.json["message"])

    @patch("services.comparison_pdf._validate_public_url")
    @patch("services.comparison_pdf.requests.get")
    def test_html_and_fake_pdf_rejected(self, get, validate):
        for response in (
            upstream(payload=b"<html>not pdf", headers={"Content-Type": "text/html"}),
            upstream(payload=b"<html>disguised as pdf"),
        ):
            get.return_value = response
            self.assertEqual(self.get().status_code, 415)

    @patch("services.comparison_pdf._validate_public_url")
    @patch("services.comparison_pdf.requests.get")
    def test_size_limit_by_header_and_stream(self, get, validate):
        get.return_value = upstream(headers={
            "Content-Type": "application/pdf", "Content-Length": str(MAX_PDF_BYTES + 1),
        })
        self.assertEqual(self.get().status_code, 413)
        with patch("services.comparison_pdf.MAX_PDF_BYTES", 8):
            get.return_value = upstream()
            self.assertEqual(self.get().status_code, 413)

    @patch("services.comparison_pdf._validate_public_url")
    @patch("services.comparison_pdf.requests.get", side_effect=requests.Timeout)
    def test_timeout(self, get, validate):
        self.assertEqual(self.get().status_code, 504)

    @patch("services.comparison_pdf.socket.getaddrinfo")
    def test_private_dns_is_rejected(self, resolve):
        resolve.return_value = [(socket.AF_INET, socket.SOCK_STREAM, 6, "", ("127.0.0.1", 443))]
        with self.assertRaises(PdfFetchError):
            _validate_public_url(SPD, "www.spd.de")

    @patch("services.comparison_pdf.socket.getaddrinfo")
    @patch("services.comparison_pdf.requests.get")
    def test_redirect_to_other_host_or_http_is_rejected(self, get, resolve):
        resolve.return_value = [(socket.AF_INET, socket.SOCK_STREAM, 6, "", ("1.1.1.1", 443))]
        for target in ("https://127.0.0.1/a.pdf", "https://example.com/a.pdf", "http://www.spd.de/a.pdf"):
            get.reset_mock()
            get.return_value = upstream(status=302, headers={"Location": target})
            self.assertEqual(self.get().status_code, 502)
            self.assertEqual(get.call_count, 1)

    @patch("services.comparison_pdf._validate_public_url")
    @patch("services.comparison_pdf.requests.get")
    def test_same_host_redirect_and_loop_limit(self, get, validate):
        get.side_effect = [
            upstream(status=302, headers={"Location": "/moved.pdf"}), upstream(),
        ]
        self.assertEqual(self.get().data, PDF)
        self.assertEqual(validate.call_count, 2)
        get.side_effect = None
        get.return_value = upstream(status=302, headers={"Location": "/loop.pdf"})
        self.assertEqual(self.get().status_code, 502)

    @unittest.skipUnless(os.environ.get("LIVE_PDF_TEST") == "1", "opt-in live source test")
    def test_live_spd_pdf(self):
        response = self.get()
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True) if response.mimetype != "application/pdf" else "")
        self.assertTrue(response.data.startswith(b"%PDF-"))
        output = DATA.parents[2] / "build/test-spd.pdf"
        output.parent.mkdir(exist_ok=True)
        output.write_bytes(response.data)
        print(f"SPD live proxy: {response.status_code}, {len(response.data)} bytes, CORS={response.headers.get('Access-Control-Allow-Origin')}")


if __name__ == "__main__":
    unittest.main()
