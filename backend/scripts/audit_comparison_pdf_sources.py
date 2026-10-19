"""Download the exact original PDFs used by comparison quotes for an opt-in audit."""
import concurrent.futures
import json
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "backend"))
from services.comparison_pdf import _fetch_pdf

data = json.loads((ROOT / "assets/data/party_comparison_2025.json").read_text(encoding="utf-8"))
sources = {source["id"]: source for source in data["sources"]}
out = ROOT / "build/party-pdf-audit"
out.mkdir(parents=True, exist_ok=True)
grouped = {}
web = []
for index, quote in enumerate(data["excerpts"]):
    url = quote.get("sourceUrl") or sources[quote["sourceId"]]["url"]
    if urlsplit(url).path.lower().endswith(".pdf"):
        grouped.setdefault(url, []).append(index)
    else:
        web.append({"index": index, "url": url, "sourceId": quote["sourceId"], "topicId": quote["topicId"]})

def download(item):
    number, (url, indices) = item
    row = {"url": url, "indices": indices}
    try:
        payload = _fetch_pdf(url)
        path = out / f"original-{number}.pdf"
        path.write_bytes(payload)
        row.update(path=path.relative_to(ROOT).as_posix(), bytes=len(payload))
    except Exception as error:
        row["error"] = str(error)
    print(json.dumps({"quotes": len(indices), **row}, ensure_ascii=True), flush=True)
    return row

with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    documents = list(pool.map(download, enumerate(sorted(grouped.items()))))
manifest = {"documents": documents, "webSources": web}
(out / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
print(f"PDFs: {len(documents)}, downloaded: {sum('path' in d for d in documents)}, web quotes: {len(web)}")
