#!/usr/bin/env python3
"""Continuously upload demo heat points across the gym layout."""

from __future__ import annotations

import argparse
import math
import random
import time
from dataclasses import dataclass
from pathlib import Path
from typing import List

from google.cloud import firestore
from google.oauth2 import service_account

DEFAULT_PROJECT = "gymsight-34788"
DEFAULT_KEY = "/Users/max/keys/gymsight-admin.json"
DEFAULT_RADAR_COLLECTION = "radar"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Upload looping demo heat points to Firestore")
    parser.add_argument("--project", default=DEFAULT_PROJECT)
    parser.add_argument("--key", default=DEFAULT_KEY)
    parser.add_argument("--min-points", type=int, default=2)
    parser.add_argument("--max-points", type=int, default=4)
    parser.add_argument("--interval", type=float, default=1.2)
    parser.add_argument("--frames", type=int, default=0, help="Number of frames to send (0 = infinite)")
    parser.add_argument(
        "--radar-collection",
        default=DEFAULT_RADAR_COLLECTION,
        help="Collection that stores per-point radar docs",
    )
    parser.add_argument(
        "--radar-prefix",
        default="demo",
        help="Prefix for radar document IDs (suffix increments per point)",
    )
    parser.add_argument("--dry-run", action="store_true", help="Print payload without writing")
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--skip-initial-clear", action="store_true", help="Do not wipe existing radar docs before starting")
    return parser.parse_args()


def make_client(project: str, key_path: str | None) -> firestore.Client:
    if key_path:
        path = Path(key_path).expanduser()
        if not path.exists():
            raise FileNotFoundError(path)
        creds = service_account.Credentials.from_service_account_file(str(path))
        return firestore.Client(project=project, credentials=creds)
    return firestore.Client(project=project)


@dataclass
class Blob:
    x: float
    y: float
    vx: float
    vy: float
    heat: float
    wobble: float
    target_x: float
    target_y: float
    age: int = 0

    def step(self, jitter: float) -> None:
        self.x += self.vx + random.uniform(-jitter, jitter) * self.wobble
        self.y += self.vy + random.uniform(-jitter, jitter) * self.wobble
        self.vx *= 0.997 + random.uniform(-0.0015, 0.0015)
        self.vy *= 0.997 + random.uniform(-0.0015, 0.0015)
        self.heat = max(0.65, min(1.0, self.heat + random.uniform(-0.02, 0.02)))
        self.age += 1

    def distance_to_target(self) -> float:
        return math.hypot(self.target_x - self.x, self.target_y - self.y)

    def assign_target(self, target_x: float, target_y: float, speed_range: tuple[float, float]) -> None:
        dx = target_x - self.x
        dy = target_y - self.y
        distance = math.hypot(dx, dy)
        if distance == 0:
            distance = 1e-6
        speed = random.uniform(*speed_range)
        self.vx = dx / distance * speed
        self.vy = dy / distance * speed
        self.target_x = target_x
        self.target_y = target_y

    def as_point(self) -> dict:
        return {
            "x": round(max(0.0, min(1.0, self.x)), 4),
            "y": round(max(0.0, min(1.0, self.y)), 4),
            "value": round(self.heat, 3),
        }

    def expired(self, margin: float, max_age: int) -> bool:
        return (
            self.age > max_age
            or self.x < -margin
            or self.x > 1 + margin
            or self.y < -margin
            or self.y > 1 + margin
        )


class BlobField:
    def __init__(self, min_points: int, max_points: int) -> None:
        self.min_points = min_points
        self.max_points = max_points
        self._blobs: List[Blob] = []
        self._edge_margin = 0.08
        self._jitter = 0.006
        self._max_age = 2400
        self._retarget_ticks = 220
        self._interior_band = (0.25, 0.75)
        self._speed_range = (0.01, 0.035)

    def advance(self) -> List[dict]:
        target = random.randint(self.min_points, self.max_points)
        self._blobs = [b for b in self._blobs if not b.expired(self._edge_margin * 1.6, self._max_age)]
        while len(self._blobs) < target:
            self._blobs.append(self._spawn_blob())
        if len(self._blobs) > target:
            self._blobs = self._blobs[:target]

        for blob in self._blobs:
            blob.step(self._jitter)
            if blob.distance_to_target() < 0.08 or (blob.age % self._retarget_ticks == 0):
                tx, ty = self._pick_target()
                blob.assign_target(tx, ty, self._speed_range)

        return [blob.as_point() for blob in self._blobs]

    def _spawn_blob(self) -> Blob:
        inner_min, inner_max = self._interior_band
        x = random.uniform(inner_min, inner_max)
        y = random.uniform(inner_min, inner_max)

        target_x, target_y = self._pick_target()
        heat = random.uniform(0.7, 0.9)
        wobble = random.uniform(0.25, 0.55)
        blob = Blob(x=x, y=y, vx=0.0, vy=0.0, heat=heat, wobble=wobble, target_x=target_x, target_y=target_y)
        blob.assign_target(target_x, target_y, self._speed_range)
        return blob

    def _pick_target(self) -> tuple[float, float]:
        return (
            random.uniform(self._interior_band[0], self._interior_band[1]),
            random.uniform(self._interior_band[0], self._interior_band[1]),
        )


def _clear_radar_collection(client: firestore.Client, radar_ref: firestore.CollectionReference) -> None:
    docs = list(radar_ref.stream())
    if not docs:
        return
    batch = client.batch()
    for doc in docs:
        batch.delete(doc.reference)
    batch.commit()


def main() -> None:
    args = parse_args()
    field = BlobField(args.min_points, args.max_points)
    client = None
    radar_ref = None
    if not args.dry_run:
        client = make_client(args.project, args.key)
        radar_ref = client.collection(args.radar_collection)
        if not args.skip_initial_clear:
            _clear_radar_collection(client, radar_ref)

    tick = 0
    target = args.frames if args.frames > 0 else None
    last_ids: List[str] = []
    try:
        while target is None or tick < target:
            points = field.advance()
            if args.dry_run:
                print({"radar": points})
            else:
                batch = client.batch()
                for doc_id in last_ids:
                    batch.delete(radar_ref.document(doc_id))
                new_ids: List[str] = []
                for idx, point in enumerate(points):
                    doc = radar_ref.document(f"{args.radar_prefix}_{tick:05d}_{idx:02d}")
                    new_ids.append(doc.id)
                    batch.set(
                        doc,
                        {
                            "x": point["x"],
                            "y": point["y"],
                            "value": point["value"],
                            "source": "demo",
                        },
                    )
                batch.commit()
                last_ids = new_ids
                if args.verbose:
                    print(f"frame {tick} -> radar ({len(points)} points)")
            tick += 1
            time.sleep(max(0.05, args.interval))
    except KeyboardInterrupt:
        print("\nStopped demo heat feed")


if __name__ == "__main__":
    main()
