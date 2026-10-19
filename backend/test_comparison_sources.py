import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from flask import Flask
from flask_cors import CORS

from services.comparison_sources import (
    SOURCE_DIRECTORY, create_comparison_sources_blueprint, read_original,
)
from services.comparison_pdf import create_comparison_pdf_blueprint

ROOT = Path(__file__).resolve().parents[1]


class StoredOriginalTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)
        self.url = 'https://original.example/programme'
        self.payload = json.dumps({'title': 'Original', 'blocks': [
            {'tag': 'p', 'text': 'Geprüfte Aussage.'}]}).encode('utf-8')
        self.entry = {'kind': 'web', 'file': 'original.json',
                      'sha256': hashlib.sha256(self.payload).hexdigest()}
        (self.directory / 'original.json').write_bytes(self.payload)
        self.write_index()
        app = Flask(__name__)
        CORS(app)
        app.register_blueprint(create_comparison_sources_blueprint(self.directory))
        self.client = app.test_client()

    def write_index(self):
        (self.directory / 'index.json').write_text(json.dumps(
            {'sources': {self.url: self.entry}}), encoding='utf-8')

    def test_web_original_and_cors(self):
        response = self.client.get('/comparison/source', query_string={'url': self.url},
                                   headers={'Origin': 'http://localhost:5555'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['blocks'][0]['text'], 'Geprüfte Aussage.')
        self.assertEqual(response.headers['Access-Control-Allow-Origin'], 'http://localhost:5555')

    @patch('requests.get')
    def test_unknown_url_is_never_downloaded(self, get):
        for url in ['http://127.0.0.1/secret', self.url + '?target=private']:
            response = self.client.get('/comparison/source', query_string={'url': url})
            self.assertEqual(response.status_code, 403)
        get.assert_not_called()

    def test_corrupt_file_is_rejected(self):
        (self.directory / 'original.json').write_bytes(b'changed')
        with self.assertRaises(ValueError):
            read_original(self.url, self.directory)
        self.assertEqual(self.client.get('/comparison/source', query_string={'url': self.url}).status_code, 503)

    def test_path_outside_registry_directory_is_rejected(self):
        self.entry['file'] = '../secret.json'
        self.write_index()
        with self.assertRaises(ValueError):
            read_original(self.url, self.directory)


class AllComparisonSourcesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = json.loads((ROOT / 'assets/data/party_comparison_2025.json').read_text(encoding='utf-8'))
        cls.sources = {s['id']: s for s in cls.data['sources']}
        app = Flask(__name__)
        CORS(app)
        app.register_blueprint(create_comparison_sources_blueprint())
        app.register_blueprint(create_comparison_pdf_blueprint())
        cls.client = app.test_client()

    @patch('services.comparison_pdf.requests.get')
    def test_every_cited_original_loads_without_upstream_network(self, get):
        urls = {q.get('sourceUrl') or self.sources[q['sourceId']]['url'] for q in self.data['excerpts']}
        for url in urls:
            with self.subTest(url=url):
                entry, payload = read_original(url)
                endpoint = '/comparison/pdf' if entry['kind'] == 'pdf' else '/comparison/source'
                response = self.client.get(endpoint, query_string={'url': url})
                self.assertEqual(response.status_code, 200)
                if entry['kind'] == 'pdf':
                    self.assertTrue(response.data.startswith(b'%PDF-'))
                    self.assertEqual(response.data, payload)
                else:
                    self.assertGreater(len(response.json['blocks']), 0)
        get.assert_not_called()

    def test_registry_files_are_complete_and_integrity_checked(self):
        registry = json.loads((SOURCE_DIRECTORY / 'index.json').read_text(encoding='utf-8'))['sources']
        self.assertEqual(len(registry), 52)
        for url, entry in registry.items():
            with self.subTest(url=url):
                actual_entry, payload = read_original(url)
                self.assertEqual(actual_entry, entry)
                self.assertEqual(hashlib.sha256(payload).hexdigest(), entry['sha256'])


if __name__ == '__main__':
    unittest.main()
