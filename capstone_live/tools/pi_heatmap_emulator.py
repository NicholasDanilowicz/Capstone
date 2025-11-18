#!/usr/bin/env python3
"""Fake Pi heatmap publisher for local UI testing."""

from __future__ import annotations

import argparse
import math
import random
import time
from datetime import datetime, timezone
from typing import Iterable, Tuple

from google.cloud import firestore
from google.oauth2 import service_account

ZONE_LAYOUT = [
    ("dumbbells", 0.15, 0.08, 0.70, 0.18),
    ("benches", 0.22, 0.30, 0.56, 0.26),
    ("left_racks", 0.06, 0.26, 0.14, 0.48),
    ("right_racks", 0.80, 0.24, 0.14, 0.50),
    ("barbell", 0.15, 0.60, 0.70, 0.32),
]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Emulate Pi heatmap feed by writing frames to Firestore.")
    parser.add_argument("--project", required=True, help="Firebase/Firestore project ID")
    parser.add_argument("--key", help="Path to service-account JSON. If omitted, uses ADC/env credentials.")
    parser.add_argument("--document", default="heatmap/current", help="Target document path (collection/doc)")
    parser.add_argument("--rows", type=int, default=32)
    parser.add_argument("--cols", type=int, default=24)
    parser.add_argument("--frames", type=int, default=600, help="How many frames to emit (0 = infinite)")
    parser.add_argument("--interval", type=float, default=0.35, help="Seconds between frames")
    parser.add_argument("--base", type=float, default=15.0, help="Baseline temperature/occupancy value")
    parser.add_argument("--noise", type=float, default=6.0, help="Random noise amplitude")
    return parser.parse_args()


def make_client(project: str, key_path: str | None) -> firestore.Client:
    if key_path:
        creds = service_account.Credentials.from_service_account_file(key_path)
        return firestore.Client(project=project, credentials=creds)
    return firestore.Client(project=project)


def rectangular_region(rows: int, cols: int, meta: Tuple[str, float, float, float, float]) -> Tuple[str, range, range]:
    zone_id, left, top, width, height = meta
    start_col = max(0, int(cols * left))
    end_col = min(cols, int(cols * (left + width)))
    start_row = max(0, int(rows * top))
    end_row = min(rows, int(rows * (top + height)))
    return zone_id, range(start_row, end_row), range(start_col, end_col)


def make_frame(tick: int, rows: int, cols: int, base: float, noise: float) -> Iterable[float]:
    values = [base + random.uniform(-noise, noise) for _ in range(rows * cols)]
    for idx, meta in enumerate(ZONE_LAYOUT):
        _, row_range, col_range = rectangular_region(rows, cols, meta)
        phase = tick * 0.15 + idx * 0.8
        intensity = 40 + 45 * (0.5 + 0.5 * math.sin(phase))
        row_mid = (row_range.start + row_range.stop - 1) / 2
        col_mid = (col_range.start + col_range.stop - 1) / 2
        row_span = max(1, row_range.stop - row_range.start)
        col_span = max(1, col_range.stop - col_range.start)
        for r in row_range:
            for c in col_range:
                pos = r * cols + c
                if 0 <= pos < len(values):
                    row_factor = 1 - abs(r - row_mid) / (row_span + 1)
                    col_factor = 1 - abs(c - col_mid) / (col_span + 1)
                    falloff = max(0.15, (row_factor + col_factor) / 2)
                    values[pos] += falloff * intensity
    return [round(v, 2) for v in values]


def main() -> None:
    args = parse_args()
    client = make_client(args.project, args.key)
    if "/" not in args.document:
        raise SystemExit("--document must be in the form 'collection/doc'")
    collection, doc_id = args.document.split("/", 1)
    doc_ref = client.collection(collection).document(doc_id)

    frame_count = 0
    target = args.frames if args.frames > 0 else None
    try:
        while target is None or frame_count < target:
            payload = {
                "rows": args.rows,
                "cols": args.cols,
                "data": make_frame(frame_count, args.rows, args.cols, args.base, args.noise),
                "ts": datetime.now(timezone.utc).isoformat(),
                "source": "pi-emulator",
            }
            doc_ref.set(payload)
            print(f"pushed frame {frame_count}")
            frame_count += 1
            time.sleep(args.interval)
    except KeyboardInterrupt:
        print("\nStopped emulator")


if __name__ == "__main__":
    main()
