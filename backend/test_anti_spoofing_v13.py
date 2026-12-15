"""Local integration/logic tests. No real model accuracy or Firestore claimed."""
import ast
import hashlib
import io
import json
from pathlib import Path
import secrets
import tempfile
from threading import RLock
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch
import cv2
import numpy as np
from PIL import Image
import anti_spoofing as pad
import install_antispoofing as installer

APP = Path(__file__).with_name('app.py')
FACE = np.array([80,70,100,120,105,100,155,100,130,140,110,165,150,165,.95],dtype=np.float32)
IMAGE = np.full((300,300,3), 120, dtype=np.uint8)

class ModelTests(unittest.TestCase):
    def test_bgr_raw_shape(self):
        image = np.zeros_like(IMAGE); image[:]=(15,90,240)
        t=pad.prepare_input(image,FACE)
        self.assertEqual(t.shape,(1,3,80,80)); self.assertEqual(t.dtype,np.float32)
        self.assertEqual(t[0,:,0,0].tolist(),[15.,90.,240.]); self.assertTrue(t.flags.c_contiguous)
    def test_bad_crop(self):
        for face in [[0,0,10,10],[-1,0,100,100],[250,250,100,100],[0,0,np.nan,100]]:
            with self.assertRaises(pad.PadQualityError): pad.prepare_input(IMAGE,face)
    def test_invalid_images(self):
        for image in [None,np.zeros((100,100),np.uint8),IMAGE.astype(np.float32)]:
            with self.assertRaises(pad.PadQualityError): pad.prepare_input(image,FACE)
    def test_softmax(self):
        probs=pad._probabilities([[10000,10010,10000]])
        self.assertAlmostEqual(float(probs.sum()),1.0); self.assertGreater(probs[1],.99)
    def test_invalid_logits(self):
        for logits in [[[1,2]],[[1,np.nan,2]],[[1,np.inf,2]]]:
            with self.assertRaises(pad.PadUnavailable):pad._probabilities(logits)
    def test_decisions(self):
        for probs,result in [([.02,.96,.02],'live'),([.49,.02,.49],'suspected_spoof'),([.2,.6,.2],'uncertain')]:
            with patch.object(pad,'_infer',return_value=np.array(probs)):
                self.assertEqual(pad.check_live(IMAGE,FACE),result)
    def test_missing_and_modified_model(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'m.onnx'
            with self.assertRaises(pad.PadUnavailable):pad.verify_model(p)
            p.write_bytes(b'wrong')
            with self.assertRaises(pad.PadUnavailable):pad.verify_model(p)
    def test_inference_error(self):
        s=Mock();s.run.side_effect=RuntimeError('test')
        with patch.object(pad,'_get_runtime',return_value=(s,'input','output')):
            with self.assertRaises(pad.PadUnavailable):pad.check_live(IMAGE,FACE)

class IntegrationTests(unittest.TestCase):
    def setUp(self):
        self.session=dict(ocr=True,face=True,addressConfirmed=True,identityDeadline=1000.,electoralAreaCandidate={'electionId':'btw_2025'},documentFeature=np.ones(4),selfieFeature=np.ones(4),documentDigest=hashlib.sha256(b'doc').digest(),padSelfie=True)
        self.check=Mock(return_value='live'); self.recognizer=Mock()
        self.recognizer.feature.return_value=np.ones(4);self.recognizer.match.return_value=.9
        self.files={};self.form={};self.now=100.
        self.ns=dict(np=np,cv2=cv2,hashlib=hashlib,io=io,Image=Image,secrets=secrets,
            time=SimpleNamespace(monotonic=lambda:self.now),
            verification_sessions={'u':self.session},voting_grants={},_voting_lock=RLock(),_face_recognizer_lock=RLock(),
            get_authenticated_user=lambda:{'uid':'u'},get_verification_session=lambda uid:self.session,
            request=SimpleNamespace(files=self.files,form=self.form),jsonify=lambda *a,**kw:a[0] if a else kw,
            _bounded_face_image=lambda raw,*a:IMAGE,detect_face=Mock(return_value=FACE),get_face_feature=Mock(return_value=np.ones(4)),
            face_recognizer=self.recognizer,check_live=self.check,PadQualityError=pad.PadQualityError,PadUnavailable=pad.PadUnavailable,
            FACE_MATCH_THRESHOLD=.363,LIVENESS_SECONDS=120,LIVENESS_MAX_FRAMES=100,LIVENESS_MIN_INTERVAL=.45,LIVENESS_RETRIES=3,
            app=SimpleNamespace(logger=Mock()),db=Mock())
        names={'_face_verify_impl','_liveness_session','_pose_measurement','_new_liveness_challenge','_challenge_reply','_advance_pose','_finish_liveness','liveness_start','liveness_frame'}
        nodes=[n for n in ast.parse(APP.read_text(encoding='utf-8-sig')).body if isinstance(n,ast.FunctionDef) and n.name in names]
        for n in nodes:n.decorator_list=[]
        exec(compile(ast.Module(body=nodes,type_ignores=[]),str(APP),'exec'),self.ns)
    def call(self,name,*args):
        result=self.ns[name](*args);return result if isinstance(result,tuple) else (result,200)
    def selfie(self):
        self.files.update(documentImage=io.BytesIO(b'doc'),selfieImage=io.BytesIO(b'selfie'))
        return self.call('_face_verify_impl')
    def start_frame(self):
        d,c=self.call('liveness_start');self.assertEqual(c,200)
        self.form.update(challengeId=d['challengeId'],nonce=d['nonce']);self.now+=1
        self.files['image']=io.BytesIO(b'frame')
    def test_selfie_live(self):
        d,c=self.selfie();self.assertEqual(c,200);self.assertTrue(d['faceMatch']);self.assertTrue(self.session['padSelfie']);self.check.assert_called_once()
        self.assertIs(self.check.call_args.args[0],IMAGE);self.assertIs(self.check.call_args.args[1],FACE)
        self.assertIs(self.recognizer.alignCrop.call_args.args[1],FACE)
        self.ns['get_face_feature'].assert_called_once() # only document
    def test_selfie_uncertain(self):
        self.check.return_value='uncertain';self.assertEqual(self.selfie()[1],400);self.assertFalse(self.session['padSelfie']);self.recognizer.match.assert_not_called()
    def test_selfie_spoof(self):
        self.check.return_value='suspected_spoof';self.assertEqual(self.selfie()[1],403);self.assertFalse(self.ns['verification_sessions'])
    def test_selfie_model_missing(self):
        self.check.side_effect=pad.PadUnavailable();self.assertEqual(self.selfie()[1],503);self.assertFalse(self.ns['verification_sessions'])
    def test_selfie_quality(self):
        self.check.side_effect=pad.PadQualityError();self.assertEqual(self.selfie()[1],400);self.assertFalse(self.session['padSelfie'])
    def test_selfie_identity_mismatch(self):
        self.recognizer.match.return_value=.1;d,c=self.selfie();self.assertFalse(d['faceMatch']);self.assertFalse(self.session['padSelfie'])
    def test_selfie_invalid_match(self):
        self.recognizer.match.return_value=float('inf');d,c=self.selfie();self.assertFalse(d['faceMatch'])
    def test_missing_pad_selfie_blocks_challenge(self):
        self.session.pop('padSelfie');self.assertEqual(self.call('liveness_start')[1],403)
    def test_no_direct_completion(self):
        self.assertEqual(self.call('_finish_liveness','u',self.session)[1],403);self.ns['db'].collection.assert_not_called()
    def test_frame_uncertain_no_progress(self):
        self.start_frame();self.session['livenessChallenge']['stable']=1
        self.check.return_value='uncertain';d,c=self.call('liveness_frame');self.assertEqual(c,200);self.assertEqual(d['feedback'],'padUncertain');self.assertEqual(d['step'],0);self.assertEqual(self.session['livenessChallenge']['stable'],0);self.assertFalse(self.ns['voting_grants'])
    def test_frame_spoof_blocks(self):
        self.start_frame();self.check.return_value='suspected_spoof';self.assertEqual(self.call('liveness_frame')[1],403);self.assertFalse(self.ns['verification_sessions']);self.assertFalse(self.ns['voting_grants'])
    def test_frame_model_error(self):
        self.start_frame();self.check.side_effect=pad.PadUnavailable();self.assertEqual(self.call('liveness_frame')[1],503);self.assertFalse(self.ns['verification_sessions']);self.assertFalse(self.ns['voting_grants'])
    def test_frame_quality(self):
        self.start_frame();self.check.side_effect=pad.PadQualityError();d,c=self.call('liveness_frame');self.assertEqual(d['feedback'],'padUncertain');self.assertEqual(d['step'],0)
    def test_frame_live_but_identity_wrong(self):
        self.start_frame();self.recognizer.match.return_value=.1;self.assertEqual(self.call('liveness_frame')[1],403);self.assertFalse(self.ns['voting_grants'])
    def test_frame_live_and_match(self):
        self.start_frame();d,c=self.call('liveness_frame');self.assertEqual(c,200);self.assertEqual(d['feedback'],'stable');self.check.assert_called_once()
        self.assertIs(self.check.call_args.args[1],self.recognizer.alignCrop.call_args.args[1])

if __name__=='__main__':unittest.main(verbosity=2)
