#!/usr/bin/env python3
"""Print the latest heatmap/current Firestore document for quick verification."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from google.cloud import firestore
from google.cloud.firestore_v1 import DocumentSnapshot
from google.oauth2 import service_account

DEFAULT_PROJECT = "gymsight-34788"
DEFAULT_KEY = "/Users/max/keys/gymsight-admin.json"
DEFAULT_DOCUMENT = "heatmap/current"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Dump the current heatmap document")
    parser.add_argument("--project", default=DEFAULT_PROJECT)
    parser.add_argument("--key", default=DEFAULT_KEY)
    parser.add_argument("--document", default=DEFAULT_DOCUMENT, help="Collection/doc path")
    return parser.parse_args()


def make_client(project: str, key_path: str | None) -> firestore.Client:
    if key_path:
        path = Path(key_path).expanduser()
        if not path.exists():
            raise FileNotFoundError(path)
        creds = service_account.Credentials.from_service_account_file(str(path))
        return firestore.Client(project=project, credentials=creds)
    return firestore.Client(project=project)


def _stringify(value):
    if value is None:
        return None
    if hasattr(value, "isoformat"):
        try:
            return value.isoformat()
        except Exception:  # pragma: no cover - fallback for unexpected types
            return str(value)
    return value


def main() -> None:
    args = parse_args()
    client = make_client(args.project, args.key)
    doc: DocumentSnapshot = client.document(args.document).get()
    if not doc.exists:
        print("Document not found")
        return
    data = doc.to_dict() or {}
    summary = {
        "path": doc.reference.path,
        "ts": _stringify(data.get("ts") or data.get("at")),
        "rows": data.get("rows"),
        "cols": data.get("cols"),
        "source": data.get("source"),
        "update_time": _stringify(doc.update_time),
    }
    print(json.dumps(summary, indent=2))
    if "data" in data:
        print(f"data points: {len(data['data'])}")


if __name__ == "__main__":
    main()
