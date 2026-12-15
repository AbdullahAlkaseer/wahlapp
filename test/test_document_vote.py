"""Ein Ausweis wählt nur einmal: echter Dienst, Firestore im Speicher."""
import os
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'backend'))

from services import vote_submission_service as service_module  # noqa: E402
from services.document_hash import document_hash, load_id_hash_secret  # noqa: E402


class Ref:
    def __init__(self, store, path):
        self.store, self.path = store, path

    def collection(self, name):
        return Ref(self.store, f'{self.path}/{name}'.lstrip('/'))

    def document(self, key=None):
        return Ref(self.store, f'{self.path}/{key or "auto%d" % len(self.store)}')

    def get(self, transaction=None):
        data = self.store.get(self.path)
        return SimpleNamespace(exists=data is not None, to_dict=lambda: data)


class Db(Ref):
    def __init__(self):
        super().__init__({'users/a': {}, 'users/b': {}}, '')

    def transaction(self):
        return SimpleNamespace(set=lambda ref, data: self.store.__setitem__(ref.path, data))


VOTE = dict(wahlkreis=dict(nummer=1, name='K', bundesland='B'),
            firstVote=dict(candidacyId='c', name='n', party='p'),
            secondVote=dict(partyId='p', shortName='P', name='Partei'))


class Tests(unittest.TestCase):
    def setUp(self):
        self.db = Db()
        self.service = service_module.VoteSubmissionService(
            self.db, SimpleNamespace(validate_vote=lambda **kw: VOTE))

    def vote(self, uid, code):
        with patch.object(service_module.firestore, 'transactional', lambda function: function):
            return self.service.submit_vote(uid, 'e', 1, 'B', 'c', 'p', lambda: None, code)

    def ballots(self):
        return [path for path in self.db.store if '/ballots/' in path]

    def test_same_id_card_with_second_account_is_rejected(self):
        self.vote('a', 'code')
        with self.assertRaises(service_module.AlreadyVotedError) as error:
            self.vote('b', 'code')
        self.assertEqual(error.exception.code, 'DOCUMENT_ALREADY_USED')
        self.assertEqual(len(self.ballots()), 1)
        self.assertNotIn('elections/e/voters/b', self.db.store)

    def test_other_id_card_may_vote(self):
        self.vote('a', 'code')
        self.vote('b', 'other')
        self.assertEqual(len(self.ballots()), 2)

    def test_stored_entry_has_no_personal_data(self):
        self.vote('a', 'code')
        self.assertEqual(self.db.store['elections/e/usedDocuments/code'], {'schemaVersion': 1})
        self.assertNotIn('code', str(self.db.store[self.ballots()[0]]))

    def test_missing_code_saves_nothing(self):
        with self.assertRaises(service_module.UserNotAllowedError):
            self.vote('a', None)
        self.assertEqual(self.ballots(), [])

    def test_hash(self):
        secret = b'x' * 32
        first = document_hash(secret, 'e', 'L01X00T47')
        self.assertEqual(first, document_hash(secret, 'e', ' lo1xoot47 '))
        self.assertNotEqual(first, document_hash(secret, 'f', 'L01X00T47'))
        self.assertNotEqual(first, document_hash(b'y' * 32, 'e', 'L01X00T47'))
        self.assertNotIn('L01X00T47', first)

    def test_secret_from_file_or_environment(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, '.env')
            with self.assertRaises(RuntimeError):
                load_id_hash_secret(path, {})
            Path(path).write_text('ID_HASH_SECRET=' + 'a' * 40 + '\n', encoding='utf-8-sig')
            self.assertEqual(load_id_hash_secret(path, {}), b'a' * 40)
            self.assertEqual(load_id_hash_secret(path, {'ID_HASH_SECRET': 'b' * 40}), b'b' * 40)


if __name__ == '__main__':
    unittest.main(verbosity=2)
