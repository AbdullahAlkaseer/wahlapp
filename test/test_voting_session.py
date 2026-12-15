"""Isolated tests of actual route functions; no Firebase, OCR or network required."""
import ast
import hashlib
import math
import re
import time
import unicodedata
import unittest
from pathlib import Path
from threading import RLock
from types import SimpleNamespace
from unittest.mock import Mock

SOURCE = Path(__file__).resolve().parents[1] / 'backend' / 'app.py'
TREE = ast.parse(SOURCE.read_text(encoding='utf-8'))
AREA = dict(electionId='btw_2025', wahlkreisNummer=139, wahlkreisName='Testkreis', bundesland='Nordrhein-Westfalen')
DATA = dict(wahlkreis=139, bundesland='Nordrhein-Westfalen', firstVoteCandidacyId='c', secondVotePartyId='p')

class UserNotAllowedError(Exception): pass
class AlreadyVotedError(Exception): pass
class RequestException(Exception): pass

class Tests(unittest.TestCase):
    def setUp(self):
        self.clock = Mock(return_value=100.)
        self.submit = Mock(return_value={'saved': True})
        self.validate = Mock(return_value={'valid': True})
        self.ns = dict(time=SimpleNamespace(monotonic=self.clock), math=math, re=re, unicodedata=unicodedata,
            VOTING_SECONDS=1200, IDENTITY_SECONDS=300, voting_grants={}, verification_sessions={}, _voting_lock=RLock(),
            UserNotAllowedError=UserNotAllowedError, AlreadyVotedError=AlreadyVotedError,
            get_authenticated_user=lambda: {'uid': 'u'}, request=SimpleNamespace(get_json=lambda **kw: DATA.copy()),
            jsonify=lambda *args, **kw: args[0] if args else kw,
            requests=SimpleNamespace(RequestException=RequestException),
            vote_submission_service=SimpleNamespace(submit_vote=self.submit),
            vote_validation_service=SimpleNamespace(validate_vote=self.validate))
        funcs = {'_active_voting_grant','_remaining_seconds','_require_voting_grant','_check_requested_area','_reset_identity_attempt','get_verification_session','_address_key','_street_key','validate_vote','submit_vote','get_identity_electoral_area','verification_status','confirm_identity_address'}
        nodes = [n for n in TREE.body if isinstance(n,ast.FunctionDef) and n.name in funcs]
        for n in nodes: n.decorator_list=[]
        exec(compile(ast.Module(body=nodes,type_ignores=[]),str(SOURCE),'exec'),self.ns)
    def grant(self, deadline=1300., uid='u', area=AREA):
        self.ns['voting_grants'][uid]={'deadline':deadline,'area':area.copy(),'documentHash':'h'}
    def call(self,name,*args):
        result=self.ns[name](*args)
        return result if isinstance(result,tuple) else (result,200)
    def test_no_grant_rejected(self):
        self.assertEqual(self.call('submit_vote','btw_2025')[1],403); self.submit.assert_not_called()
    def test_valid_grant_correct_duration(self):
        self.grant(); result, code=self.call('get_identity_electoral_area'); self.assertEqual(code,200); self.assertEqual(result['remainingSeconds'],1200)
    def test_exact_expiration(self):
        self.grant(100.); self.assertEqual(self.call('submit_vote','btw_2025')[1],403); self.assertEqual(self.ns['voting_grants'],{})
    def test_wrong_election(self):
        self.grant(); self.assertEqual(self.call('submit_vote','other')[1],403); self.submit.assert_not_called()
    def test_wrong_uid(self):
        self.grant(uid='other'); self.assertEqual(self.call('submit_vote','btw_2025')[1],403)
    def test_wrong_constituency(self):
        self.grant(); self.ns['request'].get_json=lambda **kw: dict(DATA,wahlkreis=999); self.assertEqual(self.call('submit_vote','btw_2025')[1],400); self.submit.assert_not_called()
    def test_wrong_state(self):
        self.grant(); self.ns['request'].get_json=lambda **kw: dict(DATA,bundesland='Bayern'); self.assertEqual(self.call('validate_vote','btw_2025')[1],400); self.validate.assert_not_called()
    def test_validation_requires_authentication(self):
        self.grant(); self.ns['get_authenticated_user']=lambda: None; self.assertEqual(self.call('validate_vote','btw_2025')[1],401)
    def test_valid_validation(self):
        self.grant(); self.assertEqual(self.call('validate_vote','btw_2025')[1],200); self.assertEqual(self.validate.call_args.kwargs['wahlkreis_nummer'],139)
    def test_consumed_after_success(self):
        self.grant(); self.assertEqual(self.call('submit_vote','btw_2025')[1],200); self.assertEqual(self.call('submit_vote','btw_2025')[1],403); self.submit.assert_called_once()
        self.assertEqual(self.submit.call_args.kwargs['document_hash'],'h')
    def test_expires_during_submission(self):
        self.grant();
        def fake(**kw): self.clock.return_value=1300.; kw['authorization_check'](); raise AssertionError('should have rejected')
        self.submit.side_effect=fake; self.assertEqual(self.call('submit_vote','btw_2025')[1],403)
    def test_repeat_identification_revokes_grant(self):
        self.grant(); self.ns['_reset_identity_attempt']('u'); self.assertEqual(self.call('get_identity_electoral_area')[1],403)
    def test_old_confirmation_disabled(self): self.assertEqual(self.call('confirm_identity_address')[1],410)
    def test_status_does_not_renew(self):
        self.grant(); self.clock.return_value=200.; result,_=self.call('verification_status'); self.assertEqual(result['remainingSeconds'],1100)
    def test_already_voted_consumes_grant(self):
        self.grant(); self.submit.side_effect=AlreadyVotedError('Schon gewählt'); self.assertEqual(self.call('submit_vote','btw_2025')[1],409); self.assertFalse(self.ns['voting_grants'])
    def test_used_document_code_reaches_app(self):
        error=AlreadyVotedError('Dieser Ausweis wurde bereits verwendet.'); error.code='DOCUMENT_ALREADY_USED'
        self.grant(); self.submit.side_effect=error; result,code=self.call('submit_vote','btw_2025')
        self.assertEqual(code,409); self.assertEqual(result['code'],'DOCUMENT_ALREADY_USED')
    def test_street_normalization(self):
        key=self.ns['_street_key']; self.assertEqual(key('Beispielstr.'),key('Beispielstraße')); self.assertNotEqual(key('Beispielstraße'),key('Beispiellstraße'))

if __name__=='__main__': unittest.main(verbosity=2)
