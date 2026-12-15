"""Install the PAD extension without overwriting newer unrelated backend code."""
import ast
import hashlib
import json
import os
from pathlib import Path
import shutil
import tempfile
import sys
import urllib.request

HERE = Path(__file__).resolve().parent
APP = HERE / 'app.py'
SCREEN = HERE.parent / 'lib' / 'screens' / 'liveness_screen.dart'
MARKER = '# WahlApp v13 experimental passive PAD'
IMPORT = 'import numpy as np'
PAD_IMPORT = 'from anti_spoofing import check_live, PadUnavailable, PadQualityError'
SCREEN_ANCHOR = "      case 'noFace':"
SCREEN_LINE = "      case 'padUncertain': return tr('Aufnahme nicht eindeutig. Halten Sie das Handy ruhig bei guter Beleuchtung.', 'Capture inconclusive. Hold the phone steady in good light.', 'الصورة غير واضحة بما يكفي. ثبّت الهاتف في إضاءة جيدة.');\n"


def digest(s):
    return hashlib.sha256('\n'.join(x.rstrip() for x in s.splitlines()).encode()).hexdigest()


def build_patch(code, manifest):
    if MARKER in code:
        raise ValueError('PAD ist bereits eingetragen. Keine erneute Installation. Prüfen Sie das Modell mit python anti_spoofing.py.')
    lines = code.splitlines(keepends=True)
    functions = {}
    for node in ast.parse(code).body:
        if isinstance(node, ast.FunctionDef) and node.name in manifest['guards']:
            if node.name in functions:
                raise ValueError('Mehrfach vorhandene Funktion: ' + node.name)
            start = min([node.lineno] + [d.lineno for d in node.decorator_list]) - 1
            end = node.end_lineno
            functions[node.name] = (start, end)
    for name, expected in manifest['guards'].items():
        if name not in functions:
            raise ValueError('Kompatibilitätsprüfung: Funktion fehlt: ' + name)
        start, end = functions[name]
        if digest(''.join(lines[start:end])) != expected:
            raise ValueError('Kompatibilitätsprüfung: Funktion abweichend: ' + name + '. Keine Codeänderung. Bitte aktuelle app.py prüfen lassen.')
    for name in sorted(manifest['replacements'], key=lambda n:functions[n][0], reverse=True):
        start, end = functions[name]
        lines[start:end] = manifest['replacements'][name].splitlines(keepends=True)
    result = ''.join(lines)
    if result.splitlines().count(IMPORT) != 1 or PAD_IMPORT in result:
        raise ValueError('Importstelle abweichend. Keine Codeänderung.')
    result = result.replace(IMPORT+'\n', IMPORT+'\n'+MARKER+'\n'+PAD_IMPORT+'\n',1)
    compile(result, str(APP), 'exec')
    return result


def build_screen(code):
    if "case 'padUncertain':" in code:
        return code
    if code.count(SCREEN_ANCHOR) != 1:
        raise ValueError('Liveness-Bildschirm weicht ab. Keine Codeänderung. Bitte aktuelle Datei prüfen lassen.')
    return code.replace(SCREEN_ANCHOR, SCREEN_LINE+SCREEN_ANCHOR,1)


def download_model():
    from anti_spoofing import MODEL_PATH, MODEL_URL, MODEL_SHA256, MAX_MODEL_BYTES, verify_model
    if MODEL_PATH.exists():
        verify_model()
        print('[PAD] Vorhandenes Modell: SHA-256 OK')
        return
    MODEL_PATH.parent.mkdir(parents=True, exist_ok=True)
    req=urllib.request.Request(MODEL_URL,headers={'User-Agent':'WahlApp-PAD-installer/1.0'})
    print('[PAD] Lade Modell von dokumentierter GitHub-Quelle ...',flush=True)
    with urllib.request.urlopen(req,timeout=60) as response:
        if not response.geturl().startswith('https://'):
            raise ValueError('Unzulässige Download-Weiterleitung')
        data=response.read(MAX_MODEL_BYTES+1)
    if len(data)>MAX_MODEL_BYTES or hashlib.sha256(data).hexdigest()!=MODEL_SHA256:
        raise ValueError('Modell-Prüfsumme stimmt nicht. Installation abgebrochen, keine Codeänderung.')
    atomic_write(MODEL_PATH,data)
    verify_model()
    print('[PAD] Modell: SHA-256 OK')


def atomic_write(path, data):
    fd, name=tempfile.mkstemp(prefix=path.name+'.',dir=path.parent)
    try:
        with os.fdopen(fd,'wb') as out:
            out.write(data)
        os.replace(name,path)
    finally:
        if os.path.exists(name): os.unlink(name)


def build_test_updates():
    # Adapt only the exact old v12 test fixture; never replace newer team tests.
    updates = []
    for folder in ('test', 'tests'):
        path = HERE.parent / folder / 'test_liveness.py'
        if not path.is_file():
            continue
        raw = path.read_bytes()
        code = raw.decode('utf-8-sig').replace('\r\n','\n')
        if digest(code) != '23514a8cd8d05bbc064cbee7e84a3abb1c8b671ebf535abd72f4b6a43772c8ba':
            print('[PAD] Bestehender Liveness-Test weicht ab; bleibt unverändert:', path)
            continue
        code = code.replace('ocr=True,face=True,addressConfirmed=True', 'ocr=True,face=True,padSelfie=True,addressConfirmed=True', 1)
        code = code.replace("self.ns['_pose_measurement']=self.measure", "self.ns['_pose_measurement']=self.measure\n  self.ns['PadUnavailable']=type('PadUnavailable',(RuntimeError,),{})",1)
        compile(code,str(path),'exec')
        updates.append((path,raw,code.encode('utf-8')))
    return updates


def main():
    # Perform all compatibility checks before downloading or editing the project.
    manifest=json.loads((HERE/'pad_patch.json').read_text(encoding='utf-8'))
    old_app=APP.read_bytes(); old_screen=SCREEN.read_bytes()
    updated=build_patch(old_app.decode('utf-8-sig').replace('\r\n','\n'),manifest)
    screen=build_screen(old_screen.decode('utf-8-sig').replace('\r\n','\n'))
    changes = [(APP,old_app,updated.encode('utf-8')), (SCREEN,old_screen,screen.encode('utf-8'))]
    changes += build_test_updates()
    print('[PAD] Backend und Flutter-Schnittstelle kompatibel.')
    if sys.argv[1:] == ['--check']:
        print('[PAD] Nur Kompatibilitätsprüfung: keine Dateien geändert, kein Modell geladen.')
        return
    if sys.argv[1:]:
        raise ValueError('Erlaubte Option: --check')
    import onnxruntime  # must be installed before touching source files
    from anti_spoofing import self_test
    download_model()
    self_test()
    print('[PAD] Echter Modell-Starttest erfolgreich (kein Genauigkeitstest).')
    backup=Path(tempfile.mkdtemp(prefix='WahlApp-v13-backup-'))
    for path, old, updated in changes:
        dest = backup / path.relative_to(HERE.parent)
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path,dest)
    # Reject concurrent edits; stop Flutter/backend before installation.
    if any(path.read_bytes()!=old for path,old,new in changes):
        raise ValueError('Projekt wurde während der Installation geändert. Bitte erneut prüfen.')
    written=[]
    try:
        for path,old,new in changes:
            atomic_write(path,new)
            written.append((path,old))
    except Exception:
        for path,old in reversed(written): atomic_write(path,old)
        raise
    print('[PAD] Update installiert. Sicherung:',backup)
    print('[PAD] Backend und Flutter neu starten; vollständige Identifikation erneut durchführen.')

if __name__=='__main__':
    try:
        main()
    except Exception as exc:
        raise SystemExit('[PAD] Installation fehlgeschlagen: '+str(exc))
