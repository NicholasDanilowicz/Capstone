#!/usr/bin/env python3
"""Loop an existing heatmap document so the Flutter UI keeps updating."""

from __future__ import annotations

import argparse
import copy
import time
from datetime import datetime, timezone
from pathlib import Path

from google.cloud import firestore
from google.oauth2 import service_account

DEFAULT_PROJECT = "gymsight-34788"
DEFAULT_KEY = "/Users/max/keys/gymsight-admin.json"
DEFAULT_SOURCE = "heatmap/006wFcslRtkKtQHXQJj8"
DEFAULT_TARGET = DEFAULT_SOURCE


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Replay a stored heatmap frame")
    parser.add_argument("--project", default=DEFAULT_PROJECT)
    parser.add_argument("--key", default=DEFAULT_KEY)
    parser.add_argument("--source", default=DEFAULT_SOURCE, help="Document to read once")
    parser.add_argument("--target", default=DEFAULT_TARGET, help="Document to write repeatedly")
    parser.add_argument("--interval", type=float, default=0.5, help="Seconds between writes")
    parser.add_argument("--frames", type=int, default=0, help="Number of writes (0=infinite)")
    parser.add_argument("--verbose", action="store_true")
    return parser.parse_args()


def make_client(project: str, key_path: str | None) -> firestore.Client:
    if key_path:
        path = Path(key_path).expanduser()
        if not path.exists():
            raise FileNotFoundError(path)
        creds = service_account.Credentials.from_service_account_file(str(path))
        return firestore.Client(project=project, credentials=creds)
    return firestore.Client(project=project)


def main() -> None:
    args = parse_args()
    client = make_client(args.project, args.key)

    src = client.document(args.source)
    snapshot = src.get()
    if not snapshot.exists:
        raise SystemExit(f"Source document {args.source} not found")

    payload = snapshot.to_dict() or {}
    if "data" not in payload:
        raise SystemExit("Source document has no data field")

    tgt = client.document(args.target)
    writes = 0
    target_frames = args.frames if args.frames > 0 else None
    try:
        while target_frames is None or writes < target_frames:
            body = copy.deepcopy(payload)
            body["ts"] = datetime.now(timezone.utc).isoformat()
            tgt.set(body)
            writes += 1
            if args.verbose:
                print(f"replayed frame {writes} -> {tgt.path}")
            time.sleep(max(0.01, args.interval))
    except KeyboardInterrupt:
        print("\nReplay stopped")


if __name__ == "__main__":
    main()
