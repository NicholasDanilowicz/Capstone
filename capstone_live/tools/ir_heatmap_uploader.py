#!/usr/bin/env python3
"""Upload IR heatmap frames (live or demo) to Firestore."""

from __future__ import annotations

import argparse
import json
import math
import random
import sys
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Iterable, List, Sequence

from google.cloud import firestore
from google.oauth2 import service_account

DEFAULT_PROJECT = "gymsight-34788"
DEFAULT_KEY = Path("/Users/max/keys/gymsight-admin.json")
DEFAULT_DOCUMENT = "heatmap/006wFcslRtkKtQHXQJj8"
DEFAULT_ROWS = 32
DEFAULT_COLS = 24

# Mirrors the regions defined inside HeatmapService so demo blobs align with UI
DEFAULT_LAYOUT = [
    ("dumbbells", 0.05, 0.02, 0.90, 0.20),
    ("benches", 0.30, 0.24, 0.40, 0.52),
    ("left_racks", 0.02, 0.24, 0.22, 0.75),
    ("right_racks", 0.76, 0.24, 0.22, 0.48),
    ("barbell", 0.25, 0.78, 0.73, 0.22),
]


class IRFrameSource:
    """Base class for something that can provide an IR frame."""

    rows: int
    cols: int

    def read_frame(self) -> Sequence[float]:
        raise NotImplementedError


class DemoScenarioSource(IRFrameSource):
    """Generates convincing fake blobs across the gym layout."""

    def __init__(
        self,
        rows: int = DEFAULT_ROWS,
        cols: int = DEFAULT_COLS,
        preset: str = "balanced",
        base: float = 18.0,
        noise: float = 4.0,
        layout = DEFAULT_LAYOUT,
    ) -> None:
        self.rows = rows
        self.cols = cols
        self.preset = preset
        self.base = base
        self.noise = noise
        self.layout = layout
        self.tick = 0
        self._preset_settings = self._build_preset_table(preset)

    def _build_preset_table(self, preset: str) -> dict[str, float]:
        presets = {
            "balanced": {"default": 1.0, "left_racks": 1.2, "right_racks": 1.1},
            "squat_focus": {"default": 0.9, "left_racks": 1.8, "right_racks": 1.6},
            "benches_full": {"default": 1.0, "benches": 2.0},
            "barbell_party": {"default": 1.0, "barbell": 2.2},
        }
        return presets.get(preset, presets["balanced"])

    def read_frame(self) -> Sequence[float]:
        values = [self.base + random.uniform(-self.noise, self.noise) for _ in range(self.rows * self.cols)]
        for idx, meta in enumerate(self.layout):
            zone_id, row_range, col_range = rectangular_region(self.rows, self.cols, meta)
            boost = self._preset_settings.get(zone_id, self._preset_settings.get("default", 1.0))
            sweep = 0.35 + 0.3 * math.sin(self.tick * 0.07 + idx)
            intensity = 35 + 45 * sweep * boost
            row_mid = (row_range.start + row_range.stop - 1) / 2
            col_mid = (col_range.start + col_range.stop - 1) / 2
            row_span = max(1, row_range.stop - row_range.start)
            col_span = max(1, col_range.stop - col_range.start)
            for r in row_range:
                for c in col_range:
                    pos = r * self.cols + c
                    if 0 <= pos < len(values):
                        row_factor = 1 - abs(r - row_mid) / (row_span + 1)
                        col_factor = 1 - abs(c - col_mid) / (col_span + 1)
                        falloff = max(0.12, (row_factor + col_factor) / 2)
                        values[pos] += falloff * intensity
        self.tick += 1
        return [round(v, 2) for v in values]


class RecordedFrameSource(IRFrameSource):
    """Plays back previously saved frames from disk."""

    def __init__(self, frames: List[dict], loop: bool = True) -> None:
        if not frames:
            raise ValueError("Recording contains no frames")
        first = frames[0]
        self.rows = int(first.get("rows", DEFAULT_ROWS))
        self.cols = int(first.get("cols", DEFAULT_COLS))
        self._frames = frames
        self._loop = loop
        self._cursor = 0

    @classmethod
    def from_file(cls, path: Path, loop: bool = True) -> "RecordedFrameSource":
        payload = json.loads(path.read_text())
        if isinstance(payload, dict):
            frames = payload.get("frames") or []
        elif isinstance(payload, list):
            frames = payload
        else:
            raise ValueError("Recording must be a list or contain a 'frames' key")
        return cls(frames, loop=loop)

    def read_frame(self) -> Sequence[float]:
        if self._cursor >= len(self._frames):
            if not self._loop:
                raise StopIteration
            self._cursor = 0
        frame = self._frames[self._cursor]
        self._cursor += 1
        data = frame.get("data") or frame.get("norm")
        if not isinstance(data, list):
            raise ValueError("Recording frame missing data array")
        expected = self.rows * self.cols
        if len(data) != expected:
            raise ValueError(f"Recording frame size {len(data)} != {expected}")
        return [float(v) for v in data]


class MLX90640Source(IRFrameSource):
    """Reads frames from an MLX90640 sensor."""

    def __init__(self, refresh_hz: int = 8) -> None:
        try:
            import board
            import busio
            import adafruit_mlx90640
        except ImportError as exc:  # pragma: no cover - optional dependency
            raise SystemExit(
                "MLX90640 support requires 'adafruit-circuitpython-mlx90640' (pip install)."
            ) from exc
        i2c = busio.I2C(board.SCL, board.SDA, frequency=400000)
        sensor = adafruit_mlx90640.MLX90640(i2c)
        sensor.refresh_rate = refresh_hz
        self.sensor = sensor
        self.rows = 24
        self.cols = 32
        self._buffer = [0.0] * (self.rows * self.cols)

    def read_frame(self) -> Sequence[float]:  # pragma: no cover - hardware specific
        self.sensor.getFrame(self._buffer)
        return list(self._buffer)


class AMG8833Source(IRFrameSource):
    """Reads frames from an AMG8833 sensor."""

    def __init__(self) -> None:
        try:
            import board
            import busio
            import adafruit_amg88xx
        except ImportError as exc:  # pragma: no cover - optional dependency
            raise SystemExit(
                "AMG8833 support requires 'adafruit-circuitpython-amg88xx' (pip install)."
            ) from exc
        i2c = busio.I2C(board.SCL, board.SDA)
        self.sensor = adafruit_amg88xx.AMG88XX(i2c)
        self.rows = 8
        self.cols = 8

    def read_frame(self) -> Sequence[float]:  # pragma: no cover - hardware specific
        pixels = self.sensor.pixels
        return [float(value) for row in pixels for value in row]


@dataclass
class HeatmapPublisher:
    doc_ref: firestore.DocumentReference | None
    dry_run: bool = False
    verbose: bool = False

    def publish(
        self,
        values: Sequence[float],
        rows: int,
        cols: int,
        source: str,
        extra: dict | None = None,
    ) -> None:
        if len(values) != rows * cols:
            raise ValueError("Frame length does not match rows*cols")
        payload = {
            "rows": rows,
            "cols": cols,
            "data": [round(float(v), 3) for v in values],
            "ts": datetime.now(timezone.utc).isoformat(),
            "source": source,
        }
        if extra:
            payload.update(extra)
        if self.dry_run or self.doc_ref is None:
            body = json.dumps(payload)
            print(body[:512] + ("..." if len(body) > 512 else ""))
            if not self.dry_run:
                raise RuntimeError("Document reference missing for live write")
            return
        result = self.doc_ref.set(payload)
        if self.verbose:
            write_time = getattr(result, "update_time", None)
            stamp = write_time.isoformat() if write_time else "n/a"
            print(f"pushed frame -> {self.doc_ref.path} @ {stamp}")


def rectangular_region(rows: int, cols: int, meta: tuple) -> tuple[str, range, range]:
    zone_id, left, top, width, height = meta
    start_col = max(0, int(cols * left))
    end_col = min(cols, int(cols * (left + width)))
    start_row = max(0, int(rows * top))
    end_row = min(rows, int(rows * (top + height)))
    return zone_id, range(start_row, end_row), range(start_col, end_col)


def make_client(project: str, key_path: str | Path | None) -> firestore.Client:
    if key_path:
        key_path = Path(key_path).expanduser()
        if not key_path.exists():
            raise FileNotFoundError(f"Service-account file not found: {key_path}")
        creds = service_account.Credentials.from_service_account_file(str(key_path))
        return firestore.Client(project=project, credentials=creds)
    return firestore.Client(project=project)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Upload IR frames to Firestore heatmap/current")
    parser.add_argument("--mode", choices=["live", "demo"], default="live", help="Live sensor or generated demo data")
    parser.add_argument("--sensor", choices=["mlx90640", "amg8833"], default="mlx90640", help="Sensor to use for live mode")
    parser.add_argument("--project", default=DEFAULT_PROJECT)
    parser.add_argument("--key", default=str(DEFAULT_KEY), help="Service-account JSON path")
    parser.add_argument("--document", default=DEFAULT_DOCUMENT, help="Target document path")
    parser.add_argument("--interval", type=float, default=0.4, help="Seconds between writes")
    parser.add_argument("--frames", type=int, default=0, help="Number of frames to send (0=infinite)")
    parser.add_argument("--dry-run", action="store_true", help="Print payload instead of writing")
    parser.add_argument("--verbose", action="store_true", help="Log successful Firestore writes")

    # Demo specific knobs
    parser.add_argument("--rows", type=int, default=DEFAULT_ROWS, help="Grid rows for demo mode")
    parser.add_argument("--cols", type=int, default=DEFAULT_COLS, help="Grid cols for demo mode")
    parser.add_argument("--demo-preset", choices=["balanced", "squat_focus", "benches_full", "barbell_party"], default="balanced")
    parser.add_argument("--demo-recording", type=Path, help="Path to JSON recording to play back")
    parser.add_argument("--demo-no-loop", action="store_true", help="Stop after playback once")
    parser.add_argument("--base", type=float, default=18.0, help="Base temperature/activity for demo mode")
    parser.add_argument("--noise", type=float, default=4.0, help="Noise amplitude for demo mode")

    # Live specific knobs
    parser.add_argument("--refresh", type=int, default=8, help="Refresh rate for MLX90640 (Hz)")
    return parser.parse_args()


def build_source(args: argparse.Namespace) -> IRFrameSource:
    if args.mode == "live":
        if args.sensor == "mlx90640":
            return MLX90640Source(refresh_hz=args.refresh)
        if args.sensor == "amg8833":
            return AMG8833Source()
        raise ValueError(f"Unsupported sensor {args.sensor}")

    if args.demo_recording:
        return RecordedFrameSource.from_file(args.demo_recording, loop=not args.demo_no_loop)

    return DemoScenarioSource(
        rows=args.rows,
        cols=args.cols,
        preset=args.demo_preset,
        base=args.base,
        noise=args.noise,
    )


def main() -> None:
    args = parse_args()
    doc_ref = None
    if not args.dry_run:
        client = make_client(args.project, args.key)
        doc_ref = client.document(args.document)
    source = build_source(args)
    publisher = HeatmapPublisher(doc_ref=doc_ref, dry_run=args.dry_run, verbose=args.verbose)

    target_frames = args.frames if args.frames > 0 else None
    frame_counter = 0
    try:
        while target_frames is None or frame_counter < target_frames:
            try:
                frame = source.read_frame()
            except StopIteration:
                break
            publisher.publish(frame, source.rows, source.cols, source=args.mode)
            frame_counter += 1
            time.sleep(max(0.01, args.interval))
    except KeyboardInterrupt:
        print("\nStopping uploader")


if __name__ == "__main__":
    main()
