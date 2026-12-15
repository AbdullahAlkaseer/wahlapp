"""Isolated tests of actual server routes; biometric inference and Firestore mocked."""
import ast, hashlib, io, math, secrets, unittest
from pathlib import Path
from threading import RLock
from types import SimpleNamespace
from unittest.mock import Mock
from PIL import Image
import numpy as np
SOURCE=Path(__file__).resolve().parents[1]/'backend/app.py'
NAMES={'_new_liveness_challenge','_challenge_reply','_liveness_session','_advance_pose','_finish_liveness','liveness_start','liveness_frame','legacy_liveness_disabled','_remaining_seconds','_bounded_face_image','_pose_measurement'}
AREA=dict(electionId='btw_2025',wahlkreisNummer=139,bundesland='NRW')
class Tests(unittest.TestCase):
 def setUp(self):
  self.now=100.; self.uid='u'; self.form={}; self.files={}; self.counter=0
  self.measure=Mock(return_value=(0.,'ok'))
  self.db=Mock(); self.db.collection.return_value.document.return_value.get.return_value=SimpleNamespace(exists=True,to_dict=lambda:{})
  self.db.collection.return_value.document.return_value.collection.return_value.document.return_value.get.return_value=SimpleNamespace(exists=False)
  self.ns=dict(time=SimpleNamespace(monotonic=lambda:self.now),secrets=secrets,math=math,hashlib=hashlib,io=io,Image=Image,np=np,
   verification_sessions={'u':dict(ocr=True,face=True,padSelfie=True,addressConfirmed=True,identityDeadline=400.,electoralAreaCandidate=AREA.copy(),documentHash='h',documentFeature=1,selfieFeature=2)},voting_grants={},_voting_lock=RLock(),
   get_authenticated_user=lambda:{'uid':self.uid} if self.uid else None, request=SimpleNamespace(form=self.form,files=self.files),jsonify=lambda **kw:kw,
   app=SimpleNamespace(logger=Mock()),db=self.db,firestore=SimpleNamespace(SERVER_TIMESTAMP=1,DELETE_FIELD=2),
   LIVENESS_SECONDS=120,LIVENESS_MAX_FRAMES=100,LIVENESS_MIN_INTERVAL=.45,LIVENESS_RETRIES=3,VOTING_SECONDS=1200,FACE_MATCH_THRESHOLD=.363,
   decode_image=lambda raw:np.array(Image.open(io.BytesIO(raw)).convert('RGB')))
  nodes=[n for n in ast.parse(SOURCE.read_text()).body if isinstance(n,ast.FunctionDef) and n.name in NAMES]
  for n in nodes:n.decorator_list=[]
  exec(compile(ast.Module(body=nodes,type_ignores=[]),str(SOURCE),'exec'),self.ns)
  self.ns['_pose_measurement']=self.measure
  self.ns['PadUnavailable']=type('PadUnavailable',(RuntimeError,),{})
 def call(self,name):
  result=self.ns[name]();return result if isinstance(result,tuple) else (result,200)
 def start(self):
  d,c=self.call('liveness_start');self.assertEqual(c,200);self.set_token(d);return d
 def set_token(self,d):self.form.update(challengeId=d['challengeId'],nonce=d['nonce'])
 def image(self,n):
  f=io.BytesIO();Image.new('RGB',(4,4),(n%256,n//256,10)).save(f,format='PNG');return f.getvalue()
 def frame(self,direction=0.,raw=None,advance=1.):
  self.now+=advance;self.counter+=1;self.measure.return_value=(direction,'ok');self.files['image']=io.BytesIO(raw if raw is not None else self.image(self.counter));return self.call('liveness_frame')
 def test_legacy_disabled(self): self.assertEqual(self.call('legacy_liveness_disabled')[1],410)
 def test_no_auth(self): self.uid=None; self.assertEqual(self.call('liveness_start')[1],401);self.assertEqual(self.call('liveness_frame')[1],401)
 def test_no_face(self):self.ns['verification_sessions']['u']['face']=False;self.assertEqual(self.call('liveness_start')[1],403)
 def test_no_reference(self):self.ns['verification_sessions']['u'].pop('documentFeature');self.assertEqual(self.call('liveness_start')[1],403)
 def test_random_turns(self):
  patterns=set()
  for _ in range(40):
   c=self.ns['_new_liveness_challenge'](0);p=c['poses'];self.assertEqual(len(p),9);self.assertEqual(p[::2],['center']*5);self.assertEqual(set(p[1::2]),{'left','right'});patterns.add(tuple(p))
  self.assertGreater(len(patterns),1)
 def test_no_challenge(self):self.assertEqual(self.frame()[1],403)
 def test_other_uid(self):self.start();self.uid='other';self.assertEqual(self.frame()[1],403)
 def test_old_nonce(self):self.start();d,c=self.frame();self.assertEqual(c,200);self.assertEqual(self.frame()[1],409)
 def test_replaced_challenge(self):old=self.start();self.start();self.set_token(old);self.assertEqual(self.frame()[1],409)
 def test_duplicate_pixels(self):
  self.start();raw=self.image(17);d,c=self.frame(raw=raw);self.set_token(d);self.assertEqual(self.frame(raw=raw)[1],409)
 def test_duplicate_across_retry(self):
  self.start();raw=self.image(17);self.frame(raw=raw);self.start();self.assertEqual(self.frame(raw=raw)[1],409)
 def test_expired_challenge(self):self.start();self.now+=120;self.assertEqual(self.frame()[1],408)
 def test_expired_identity(self):self.start();self.now=400;self.assertEqual(self.frame()[1],403);self.assertFalse(self.ns['verification_sessions'])
 def test_fast_request(self):self.start();self.assertEqual(self.frame(advance=.1)[1],429)
 def test_retry_limit(self):self.start();self.start();self.start();self.assertEqual(self.call('liveness_start')[1],429)
 def test_wrong_pose(self):
  d=self.start();d,c=self.frame(.3);self.assertEqual(d['step'],0);self.set_token(d);d,c=self.frame(.3);self.assertEqual(d['step'],0);self.assertFalse(self.ns['voting_grants'])
 def test_two_stable_frames(self):
  self.start();d,c=self.frame();self.assertEqual(d['step'],0);self.set_token(d);d,c=self.frame();self.assertEqual(d['step'],1)
 def test_wrong_turn(self):
  d=self.start();d,c=self.frame();self.set_token(d);d,c=self.frame();self.set_token(d);direction=-.08 if d['pose']=='left' else .08;d,c=self.frame(direction);self.assertEqual(d['step'],1)
 def test_identity_mismatch(self):
  self.start();self.now+=1;self.files['image']=io.BytesIO(self.image(1));self.measure.return_value=(None,'identityMismatch');self.assertEqual(self.call('liveness_frame')[1],403);self.assertFalse(self.ns['verification_sessions']);self.assertFalse(self.ns['voting_grants'])
 def test_complete_once(self):
  d=self.start()
  for _ in range(18):
   self.set_token(d);direction={'center':0.,'left':.08,'right':-.08}[d['pose']];d,c=self.frame(direction);self.assertEqual(c,200)
  self.assertTrue(d['verificationCompleted']);self.assertEqual(d['remainingSeconds'],1200);self.assertFalse(self.ns['verification_sessions']);self.assertEqual(self.frame()[1],403)
 def test_used_document_gets_no_grant(self):
  self.db.collection.return_value.document.return_value.collection.return_value.document.side_effect=lambda key:SimpleNamespace(get=lambda:SimpleNamespace(exists=key=='h'))
  d=self.start()
  for _ in range(18):
   self.set_token(d);direction={'center':0.,'left':.08,'right':-.08}[d['pose']];d,c=self.frame(direction)
  self.assertEqual(c,409);self.assertEqual(d['code'],'DOCUMENT_ALREADY_USED');self.assertFalse(self.ns['voting_grants']);self.assertFalse(self.ns['verification_sessions'])
 def test_invalid_image(self):self.start();self.assertEqual(self.frame(raw=b'broken')[1],400)
 def test_max_frames(self):self.start();self.ns['verification_sessions']['u']['livenessChallenge']['frames']=100;self.assertEqual(self.frame()[1],408)
if __name__=='__main__':unittest.main(verbosity=2)
