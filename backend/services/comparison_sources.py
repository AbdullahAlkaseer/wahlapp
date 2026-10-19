"""Integrity-checked, server-owned original documents for the comparison reader."""
import hashlib
import json
from pathlib import Path

from flask import Blueprint, jsonify, request

SOURCE_DIRECTORY = Path(__file__).resolve().parents[1] / "data/comparison_sources"


def read_original(url, directory=None):
    directory = Path(directory) if directory else SOURCE_DIRECTORY
    index_file = directory / "index.json"
    if not index_file.exists():
        return None
    index = json.loads(index_file.read_text(encoding="utf-8"))
    entry = index.get("sources", {}).get(url)
    if entry is None:
        return None
    filename = (directory / entry["file"]).resolve()
    if not filename.is_relative_to(directory.resolve()) or not filename.is_file():
        raise ValueError("Die gespeicherte Originalquelle fehlt.")
    payload = filename.read_bytes()
    if hashlib.sha256(payload).hexdigest() != entry["sha256"]:
        raise ValueError("Die gespeicherte Originalquelle ist beschädigt.")
    return entry, payload


def create_comparison_sources_blueprint(directory=None):
    blueprint = Blueprint("comparison_sources", __name__)

    @blueprint.get("/comparison/source")
    def original_web_source():
        try:
            original = read_original(request.args.get("url", ""), directory)
            if original is None:
                return jsonify(message="Diese Quelle ist nicht freigegeben."), 403
            entry, payload = original
            if entry["kind"] != "web":
                return jsonify(message="Diese Quelle ist ein PDF."), 415
            return jsonify(json.loads(payload))
        except (ValueError, OSError):
            return jsonify(message="Die geprüfte Originalquelle konnte nicht geladen werden."), 503

    return blueprint
