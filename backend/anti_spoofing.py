"""Experimental passive PAD for WahlApp. Local CPU inference, no image persistence.
Model: MiniFASNetV2 (yakhyo ONNX export of Minivision Silent-Face-Anti-Spoofing).
Preprocessing follows the export's documented BGR, raw float32, 2.7x crop.
Class 1 is live; classes 0 and 2 are non-live (no subtype claimed).
Thresholds are provisional, not validated security or identity probabilities.
"""
from pathlib import Path
from threading import Lock
import hashlib
import cv2
import numpy as np

MODEL_PATH = Path(__file__).resolve().parent / 'models' / 'MiniFASNetV2.onnx'
MODEL_URL = 'https://github.com/yakhyo/face-anti-spoofing/releases/download/weights/MiniFASNetV2.onnx'
# Published manifest: https://pkg.go.dev/github.com/hyz-is/arandu-liveness
MODEL_SHA256 = 'b32929adc2d9c34b9486f8c4c7bc97c1b69bc0ea9befefc380e4faae4e463907'
LIVE_MIN = 0.90
NONLIVE_MIN = 0.90
MAX_MODEL_BYTES = 5 * 1024 * 1024
_lock = Lock()
_runtime = None


class PadUnavailable(RuntimeError):
    """Model absent, wrong, incompatible, or inference failed."""


class PadQualityError(ValueError):
    """Face crop cannot be evaluated safely."""


def verify_model(path=MODEL_PATH):
    try:
        data = Path(path).read_bytes() if Path(path).stat().st_size <= MAX_MODEL_BYTES else b''
    except OSError as exc:
        raise PadUnavailable('PAD model missing or unreadable') from exc
    if hashlib.sha256(data).hexdigest() != MODEL_SHA256:
        raise PadUnavailable('PAD model SHA-256 mismatch')
    return data


def _get_runtime():
    global _runtime
    with _lock:
        if _runtime is None:
            try:
                import onnxruntime as ort
                data = verify_model()
                options = ort.SessionOptions()
                options.intra_op_num_threads = 1
                options.inter_op_num_threads = 1
                session = ort.InferenceSession(data, sess_options=options,
                                               providers=['CPUExecutionProvider'])
                inputs, outputs = session.get_inputs(), session.get_outputs()
                if (len(inputs) != 1 or len(outputs) != 1 or
                        inputs[0].type != 'tensor(float)' or
                        len(inputs[0].shape) != 4 or list(inputs[0].shape[1:]) != [3, 80, 80] or
                        (isinstance(inputs[0].shape[0], int) and inputs[0].shape[0] != 1) or
                        outputs[0].type != 'tensor(float)' or len(outputs[0].shape) != 2 or
                        outputs[0].shape[-1] != 3):
                    raise PadUnavailable('Unexpected PAD model contract')
                _runtime = (session, inputs[0].name, outputs[0].name)
            except PadUnavailable:
                raise
            except Exception as exc:
                raise PadUnavailable('PAD runtime unavailable') from exc
        return _runtime


def prepare_input(image, face):
    """Use the same YuNet box as SFace, on the original BGR image."""
    if (not isinstance(image, np.ndarray) or image.dtype != np.uint8 or
            image.ndim != 3 or image.shape[2] != 3):
        raise PadQualityError('Invalid image')
    bbox = np.asarray(face, dtype=np.float64).reshape(-1)[:4]
    if bbox.shape != (4,) or not np.isfinite(bbox).all():
        raise PadQualityError('Invalid face coordinates')
    x, y, w, h = bbox
    ih, iw = image.shape[:2]
    # Reject tiny or incomplete faces rather than fabricate missing pixels.
    if min(w, h) < 80 or x < 0 or y < 0 or x + w > iw or y + h > ih:
        raise PadQualityError('Face too small or outside image')
    # Reference exporter uses a 2.7x contextual crop, reduced to fit image,
    # with clipped boundaries, BGR channel order and no division by 255.
    scale = min((ih - 1) / h, (iw - 1) / w, 2.7)
    cx, cy = x + w / 2, y + h / 2
    x1, y1 = max(0, int(cx - w * scale / 2)), max(0, int(cy - h * scale / 2))
    x2, y2 = min(iw - 1, int(cx + w * scale / 2)), min(ih - 1, int(cy + h * scale / 2))
    crop = image[y1:y2+1, x1:x2+1]
    if not crop.size:
        raise PadQualityError('Empty face crop')
    patch = cv2.resize(crop, (80, 80), interpolation=cv2.INTER_LINEAR)
    return np.ascontiguousarray(patch.transpose(2, 0, 1)[None], dtype=np.float32)


def _probabilities(logits):
    logits = np.asarray(logits, dtype=np.float64)
    if logits.shape != (1, 3) or not np.isfinite(logits).all():
        raise PadUnavailable('Invalid PAD result')
    exp = np.exp(logits[0] - np.max(logits[0]))
    probs = exp / exp.sum()
    if not np.isfinite(probs).all():
        raise PadUnavailable('Invalid PAD probabilities')
    return probs


def _infer(tensor):
    try:
        session, input_name, output_name = _get_runtime()
        return _probabilities(session.run([output_name], {input_name: tensor})[0])
    except PadUnavailable:
        raise
    except Exception as exc:
        raise PadUnavailable('PAD inference failed') from exc


def check_live(image, face):
    """Return live, uncertain or suspected_spoof. No score leaves this module."""
    probs = _infer(prepare_input(image, face))
    if probs[1] >= LIVE_MIN:
        return 'live'
    if probs[0] + probs[2] >= NONLIVE_MIN:
        return 'suspected_spoof'
    return 'uncertain'


def self_test():
    """Runtime and output contract only; a blank tensor tests no PAD accuracy."""
    _infer(np.zeros((1, 3, 80, 80), dtype=np.float32))


if __name__ == '__main__':
    try:
        self_test()
    except PadUnavailable as exc:
        raise SystemExit(f'[PAD] FEHLER: {exc}')
    print('[PAD] Modell, SHA-256, ONNX Runtime und Ausgabevertrag OK. Keine Aussage zur Erkennungsqualität.')
