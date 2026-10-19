"""Prepare reproducible source snapshots and PDF glyph locations from reviewed originals.

Requires PyMuPDF. Input corpus is produced by the source audit, never by app users.
Run with --check to audit without writing the application assets.
"""
import argparse
import hashlib
import json
import re
import unicodedata
from collections import Counter
from pathlib import Path

import pymupdf

ROOT = Path(__file__).resolve().parents[2]


def normalized(text):
    return ''.join(c for c in unicodedata.normalize('NFKC', text).casefold() if c.isalnum())


def quote_parts(quote):
    return [normalized(p) for p in re.split(r'\.{3}|\u2026', quote) if normalized(p)]


def find_parts(text, quote):
    parts = quote_parts(quote)
    if not parts:
        return None
    # Omitted passages must be explicit; every remaining quoted word must match.
    match = re.search('.{0,2000}?'.join('(' + re.escape(p) + ')' for p in parts), text)
    return [match.span(i + 1) for i in range(len(parts))] if match else None


def extract_pages(path, ocr_path=None):
    result = []
    with pymupdf.open(path) as document:
        edge_lines = Counter()
        for page in document:
            for block in page.get_text('dict')['blocks']:
                for line in block.get('lines', []):
                    if line['bbox'][1] < 72 or line['bbox'][3] > page.rect.height - 90:
                        edge_lines[''.join(s['text'] for s in line['spans']).strip()] += 1
        for page_number, page in enumerate(document, 1):
            glyphs = []
            text = ''
            for block in page.get_text('rawdict')['blocks']:
                for line_number, line in enumerate(block.get('lines', [])):
                    line_text = ''.join(c['c'] for s in line['spans'] for c in s['chars']).strip()
                    at_edge = line['bbox'][1] < 72 or line['bbox'][3] > page.rect.height - 90
                    if at_edge and (line_text.isdigit() or edge_lines[line_text] >= 3):
                        continue
                    line_id = len(glyphs)
                    seen = set()
                    for span in line['spans']:
                        for char in span['chars']:
                            box = char['bbox']
                            key = (char['c'], *(round(v, 1) for v in box))
                            if key in seen:
                                continue
                            seen.add(key)
                            for letter in normalized(char['c']):
                                text += letter
                                glyphs.append((page_number, line_id, box))
            if not text and ocr_path and ocr_path.exists():
                ocr = json.loads(ocr_path.read_text(encoding='utf-8'))[page_number - 1]
                for item in ocr['items']:
                    box = (item['left'], item['top'], item['left'] + item['width'], item['top'] + item['height'])
                    for letter in normalized(item['text']):
                        text += letter
                        glyphs.append((page_number, item['line'], box))
            result.append({'page': page_number, 'text': text, 'glyphs': glyphs,
                           'readable': page.get_text(), 'width': page.rect.width, 'height': page.rect.height})
    return result


def locate(pages, quote, preferred_page=None):
    ordered = sorted(pages, key=lambda p: abs(p['page'] - (preferred_page or 1)))
    for page in ordered:
        ranges = find_parts(page['text'], quote)
        if ranges:
            return rectangles(page['glyphs'], ranges), page['page']
        # A sentence may continue onto the following physical page.
        if page['page'] < len(pages):
            following = pages[page['page']]
            ranges = find_parts(page['text'] + following['text'], quote)
            if ranges and ranges[0][0] < len(page['text']) < ranges[-1][1]:
                return rectangles(page['glyphs'] + following['glyphs'], ranges), page['page']
    return None


def rectangles(glyphs, ranges):
    boxes = []
    for start, end in ranges:
        groups = {}
        for page, line, box in glyphs[start:end]:
            groups.setdefault((page, line), []).append(box)
        for (page, _), group in groups.items():
            left = min(b[0] for b in group)
            top = min(b[1] for b in group)
            right = max(b[2] for b in group)
            bottom = max(b[3] for b in group)
            boxes.append({'page': page, 'x': round(left, 3), 'y': round(top, 3),
                          'width': round(right - left, 3), 'height': round(bottom - top, 3)})
    return boxes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--proposals', action='store_true', help='Validate reviewed corrections without editing the dataset')
    parser.add_argument('--snapshots', action='store_true', help='Audit the checked-in originals without network access')
    args = parser.parse_args()
    corpus_dir = ROOT / 'build/source-corpus'
    corpus_dir.mkdir(parents=True, exist_ok=True)
    data = json.loads((ROOT / 'assets/data/party_comparison_2025.json').read_text(encoding='utf-8'))
    if args.proposals:
        changes = json.loads((corpus_dir / 'curation.json').read_text(encoding='utf-8'))
        for index, change in changes.items():
            data['excerpts'][int(index)].update({k: v for k, v in change.items() if k != 'reason'})
    sources = {s['id']: s for s in data['sources']}
    original_dir = ROOT / 'backend/data/comparison_sources'
    if args.snapshots or not (corpus_dir / 'index.json').exists():
        registry = json.loads((original_dir / 'index.json').read_text(encoding='utf-8'))['sources']
        corpus = {}
        for url, entry in registry.items():
            filename = original_dir / entry['file']
            payload = filename.read_bytes()
            if hashlib.sha256(payload).hexdigest() != entry['sha256']:
                raise ValueError('Corrupt original: ' + url)
            source = {'kind': entry['kind'], 'key': filename.stem}
            if entry['kind'] == 'pdf':
                source['path'] = str(filename.relative_to(ROOT))
                if entry.get('ocrFile'):
                    ocr = original_dir / entry['ocrFile']
                    if hashlib.sha256(ocr.read_bytes()).hexdigest() != entry['ocrSha256']:
                        raise ValueError('Corrupt OCR evidence: ' + url)
                    source['ocrPath'] = str(ocr)
            else:
                source.update(json.loads(payload))
            corpus[url] = source
    else:
        corpus_index = json.loads((corpus_dir / 'index.json').read_text(encoding='utf-8'))
        corpus = {item['url']: json.loads((corpus_dir / (item['key'] + '.json')).read_text(encoding='utf-8')) for item in corpus_index}
    extracted = {}
    matched, missing, locations = [], [], {}
    for i, quote in enumerate(data['excerpts']):
        url = quote.get('sourceUrl') or sources[quote['sourceId']]['url']
        source = corpus.get(url, {})
        row = {'index': i, 'sourceId': quote['sourceId'], 'topicId': quote['topicId'], 'text': quote['text'], 'url': url}
        if source.get('kind') == 'pdf' and source.get('path'):
            if url not in extracted:
                ocr_path = Path(source['ocrPath']) if source.get('ocrPath') else corpus_dir / (source['key'] + '.ocr.json')
                extracted[url] = extract_pages(ROOT / source['path'], ocr_path)
            found = locate(extracted[url], quote['text'], quote.get('pdfPage'))
            if found:
                boxes, page = found
                row['page'] = page
                locations.setdefault(url, {})[quote['text']] = {
                    'sha256': hashlib.sha256((ROOT / source['path']).read_bytes()).hexdigest(),
                    'page': page, 'width': extracted[url][page - 1]['width'],
                    'rectangles': boxes,
                }
                matched.append(row)
                continue
        elif source.get('kind') == 'web':
            if any(find_parts(normalized(b['text']), quote['text']) for b in source['blocks']):
                matched.append(row)
                continue
        missing.append(row)
    report = {'matched': matched, 'missing': missing}
    (corpus_dir / 'glyph-audit.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(f"Verified: {len(matched)}; unresolved: {len(missing)}")
    if not args.check:
        if missing:
            raise SystemExit('Unresolved quotations: refusing to replace verified app data.')
        if args.proposals:
            raise SystemExit('Apply and document the reviewed corrections before publishing source locations.')
        target = ROOT / 'backend/data/comparison_sources'
        target.mkdir(parents=True, exist_ok=True)
        registry = {}
        for url in {q.get('sourceUrl') or sources[q['sourceId']]['url'] for q in data['excerpts']}:
            source = corpus.get(url, {})
            if source.get('error') or not source.get('kind'):
                continue
            kind = source['kind']
            name = source['key'] + ('.pdf' if kind == 'pdf' else '.json')
            payload = (ROOT / source['path']).read_bytes() if kind == 'pdf' else json.dumps({
                'title': source['title'], 'url': url,
                'blocks': [{'tag': b['tag'], 'text': unicodedata.normalize('NFC', b['text'])} for b in source['blocks']],
                'retrievedOn': '2026-10-19',
            }, ensure_ascii=False).encode('utf-8')
            (target / name).write_bytes(payload)
            registry[url] = {'kind': kind, 'file': name, 'sha256': hashlib.sha256(payload).hexdigest()}
            ocr = Path(source['ocrPath']) if source.get('ocrPath') else corpus_dir / (source['key'] + '.ocr.json')
            if kind == 'pdf' and ocr.exists():
                ocr_payload = ocr.read_bytes()
                ocr_name = source['key'] + '.ocr.json'
                (target / ocr_name).write_bytes(ocr_payload)
                registry[url].update(ocrFile=ocr_name, ocrSha256=hashlib.sha256(ocr_payload).hexdigest())
        (target / 'index.json').write_text(json.dumps({'sources': registry}, ensure_ascii=False, indent=2), encoding='utf-8')
        (ROOT / 'assets/data/party_source_locations.json').write_text(json.dumps(locations, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')


if __name__ == '__main__':
    main()

