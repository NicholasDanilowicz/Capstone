#!/usr/bin/env python3
"""Stream IR camera hotspots directly into the Firestore `radar` collection."""

from __future__ import annotations

import argparse
import math
import random
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, List, Sequence

from google.cloud import firestore
from google.oauth2 import service_account

DEFAULT_PROJECT = "gymsight-34788"
DEFAULT_KEY = "/Users/max/keys/gymsight-admin.json"
DEFAULT_RADAR_COLLECTION = "radar"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Upload Pi IR hotspots into Firestore radar collection.")
    parser.add_argument("--project", default=DEFAULT_PROJECT, help="Firebase project ID")
    parser.add_argument("--key", help="Service-account JSON (optional on Pi if using ADC)")
    parser.add_argument("--sensor", choices=["mlx90640", "demo"], default="demo", help="Frame source")
    parser.add_argument("--radar-collection", default=DEFAULT_RADAR_COLLECTION, help="Target Firestore collection")
    parser.add_argument("--radar-prefix", default="pi", help="Document prefix used when writing points")
    parser.add_argument("--rows", type=int, default=24, help="IR sensor row count")
    parser.add_argument("--cols", type=int, default=32, help="IR sensor column count")
    parser.add_argument("--interval", type=float, default=0.4, help="Seconds between frames")
    parser.add_argument("--threshold", type=float, default=0.55, help="Normalized cutoff for hotspots")
    parser.add_argument("--max-points", type=int, default=8, help="Maximum number of simultaneous radar points")
    parser.add_argument("--dry-run", action="store_true", help="Print payload instead of touching Firestore")
    parser.add_argument("--verbose", action="store_true", help="Log each write")
    return parser.parse_args()


def make_client(project: str, key_path: str | None) -> firestore.Client:
    if key_path:
        path = Path(key_path).expanduser()
        creds = service_account.Credentials.from_service_account_file(str(path))
        return firestore.Client(project=project, credentials=creds)
    return firestore.Client(project=project)


class IRFrameSource:
    rows: int
    cols: int

    def read_frame(self) -> Sequence[float]:
        raise NotImplementedError


class DemoWaveSource(IRFrameSource):
    """Fallback generator for local testing."""

    def __init__(self, rows: int, cols: int) -> None:
        self.rows = rows
        self.cols = cols
        self.tick = 0

    def read_frame(self) -> Sequence[float]:
        values: List[float] = []
        cx = (self.cols - 1) * (0.5 + 0.35 * math.sin(self.tick * 0.08))
        cy = (self.rows - 1) * (0.5 + 0.35 * math.cos(self.tick * 0.06))
        for r in range(self.rows):
            for c in range(self.cols):
                dist2 = (c - cx) ** 2 + (r - cy) ** 2
                val = 18 + random.uniform(-2, 2) + 32 * math.exp(-dist2 / (0.25 * self.rows))
                values.append(val)
        self.tick += 1
        return values


class MLX90640Source(IRFrameSource):
    """Actual MLX90640 sensor reader."""

    def __init__(self, refresh_hz: int = 8) -> None:
        try:
            import board
            import busio
            import adafruit_mlx90640
        except ImportError as exc:
            raise SystemExit(
                "MLX90640 support requires 'adafruit-circuitpython-mlx90640'. Install via pip."
            ) from exc
        i2c = busio.I2C(board.SCL, board.SDA, frequency=400_000)
        self.sensor = adafruit_mlx90640.MLX90640(i2c)
        self.sensor.refresh_rate = refresh_hz
        self.rows = 24
        self.cols = 32
        self._buffer = [0.0 for _ in range(self.rows * self.cols)]

    def read_frame(self) -> Sequence[float]:
        self.sensor.getFrame(self._buffer)
        return list(self._buffer)


def normalize(values: Sequence[float]) -> List[float]:
    if not values:
        return []
    lo = min(values)
    hi = max(values)
    span = (hi - lo) or 1.0
    return [max(0.0, min(1.0, (val - lo) / span)) for val in values]


def frame_to_points(
    normalized: Sequence[float],
    rows: int,
    cols: int,
    threshold: float,
    max_points: int,
) -> List[dict]:
    ranked: List[tuple[float, int]] = [
        (value, idx) for idx, value in enumerate(normalized) if value >= threshold
    ]
    ranked.sort(key=lambda pair: pair[0], reverse=True)
    points: List[dict] = []
    for value, index in ranked[:max_points]:
        row = index // cols
        col = index % cols
        points.append(
            {
                "x": round((col + 0.5) / cols, 4),
                "y": round((row + 0.5) / rows, 4),
                "value": round(value, 3),
            }
        )
    return points


@dataclass
class RadarPublisher:
    collection: firestore.CollectionReference
    prefix: str
    verbose: bool = False
    _last_ids: List[str] = None  # type: ignore

    def publish(self, points: List[dict]) -> None:
        if self._last_ids is None:
            self._last_ids = []
        batch = self.collection._client.batch()
        for doc_id in self._last_ids:
            batch.delete(self.collection.document(doc_id))
        new_ids: List[str] = []
        for idx, point in enumerate(points):
            doc = self.collection.document(f"{self.prefix}_{idx:02d}")
            new_ids.append(doc.id)
            batch.set(
                doc,
                {
                    "x": point["x"],
                    "y": point["y"],
                    "value": point["value"],
                    "ts": firestore.SERVER_TIMESTAMP,
                    "source": "pi",
                },
            )
        batch.commit()
        if self.verbose:
            print(f"pushed {len(points)} points -> {self.collection.id}")
        self._last_ids = new_ids


def main() -> None:
    args = parse_args()
    client = make_client(args.project, args.key)
    radar_ref = client.collection(args.radar_collection)
    publisher = RadarPublisher(collection=radar_ref, prefix=args.radar_prefix, verbose=args.verbose)

    if args.sensor == "mlx90640":
        source: IRFrameSource = MLX90640Source()
    else:
        source = DemoWaveSource(rows=args.rows, cols=args.cols)

    rows = source.rows
    cols = source.cols
    print(f"Streaming {rows}x{cols} frames to {radar_ref.path} (mode={args.sensor})")

    try:
        while True:
            frame = source.read_frame()
            norm = normalize(frame)
            points = frame_to_points(norm, rows, cols, args.threshold, args.max_points)
            if args.dry_run:
                print(points)
            else:
                publisher.publish(points)
            time.sleep(max(0.05, args.interval))
    except KeyboardInterrupt:
        print("\nStopping radar stream")


if __name__ == "__main__":
    main()
