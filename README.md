# Capstone Project: Gym Occupancy Mobile App

Developed with Flutter client plus tooling for streaming heatmap activity into Firebase. Designed to be considered for use in an environment of gym-goers, especially those in a college-student setting (i.e. University of Virginia's Aquatic & Fitness Center (AFC)).

## General Overview
- Many gym patrons encounter a problem where they cannot tell when is the right time in the day to go workout. When rooms and exercising units are crowded, people can be discouraged due to time inefficiency or personal image. While some software such as Google Maps can somewhat address this problem, they do not account for local room/equipment occupancy. This app addresses that issue!
- In the app, you can view relative levels of occupancy per each room/equipment, which in practice is measured by infrared cameras, meaning your privacy is still protected in a gym which partners with this app.
- The app showcases a timeline of gym occupancy so you can determine when is the best time for you to commute and get your workouts in for the day!

## Heatmap Pipeline Overview

1. An IR camera (MLX90640, AMG8833, or similar) produces a grid of temperature readings.
2. `tools/ir_heatmap_uploader.py` (or any simulator) normalizes each frame, converts it into discrete heat points, and writes one document per point to the `radar` collection.
3. The Flutter app listens to the `radar` collection via `HeatmapService`/`RadarPointService`, renders the blueprint, and updates the zone stats.

> **Note:** The aggregate `heatmap/006wFcslRtkKtQHXQJj8` document is no longer used by the Flutter client. Keep every uploader focused on emitting `{ "x": <0-1>, "y": <0-1>, "value": <0-1> }` documents inside `radar`.

## Python Heatmap Uploader

> **Legacy:** This section describes the original doc-based uploader. The Flutter client now ignores `heatmap/*` and only consumes per-point docs from `radar`. Keep reading if you still need historical context, otherwise jump to [Explicit Heat Point Generator](#explicit-heat-point-generator) for the current workflow.

The uploader script can operate in **live** mode (real IR sensor) or **demo** mode (synthetic or recorded data). It emits the same payload format as the Pi emulator so the UI immediately reflects multiple blobs across zones.

### Requirements

```bash
python -m pip install google-cloud-firestore adafruit-circuitpython-mlx90640 adafruit-circuitpython-amg88xx
```

Only the Firestore dependency is needed for demo mode. The Adafruit drivers are optional and only required when using the respective sensors.

### Usage

Live MLX90640 feed (writes to production document every 400 ms):

```bash
python tools/ir_heatmap_uploader.py \
  --mode live \
  --sensor mlx90640 \
  --project gymsight-34788 \
  --key /Users/max/keys/gymsight-admin.json \
  --document heatmap/006wFcslRtkKtQHXQJj8 \
  --interval 0.4
```

Demo feed with synthetic squat-rack spikes (safe dry run that only prints payloads):

```bash
python tools/ir_heatmap_uploader.py \
  --mode demo \
  --demo-preset squat_focus \
  --frames 25 \
  --document heatmap/006wFcslRtkKtQHXQJj8 \
  --dry-run
```

Replay a recorded historical session stored in JSON:

```bash
python tools/ir_heatmap_uploader.py \
  --mode demo \
  --demo-recording recordings/afternoon_sweep.json \
  --demo-no-loop
```

Recording files can either be a top-level list of `{"rows":32,"cols":24,"data":[...]}` entries or a dictionary with a `frames` array. Set `--frames` to limit runtime (defaults to continuous streaming). Use `--dry-run` anytime you want to confirm output without touching Firestore.

Add `--verbose` to any command when you need proof that writes are landing; it logs the exact document path and Firestore write timestamp (e.g., `pushed frame -> heatmap/current @ 2025-11-18T23:11:05Z`).

### Replaying Existing Firestore Frames

If you already captured a good-looking heatmap in `heatmap/006wFcslRtkKtQHXQJj8` and just want it to loop on the radar without generating new data, run:

```bash
python tools/replay_heatmap_doc.py \
  --project gymsight-34788 \
  --key /Users/max/keys/gymsight-admin.json \
  --source heatmap/006wFcslRtkKtQHXQJj8 \
  --target heatmap/006wFcslRtkKtQHXQJj8 \
  --interval 0.5 \
  --verbose
```

This copies the existing payload, refreshes its timestamp every half-second, and lets the Flutter app keep rendering the same frame even when no new sensor data is available.

### Explicit Heat Point Generator

`tools/fake_heat_points.py` now streams synthetic hotspots exclusively into the `radar` collection. Every frame deletes the previous batch of documents created by the script and inserts a fresh set of `{ "x": 0-1, "y": 0-1, "value": 0-1 }` entries so the Flutter overlay always reflects the latest “people” positions.

Continuous fake feed (auto-ID docs under `radar/`) every 600 ms:

```bash
python tools/fake_heat_points.py \
  --project gymsight-34788 \
  --key /Users/max/keys/gymsight-admin.json \
  --interval 0.6 \
  --radar-collection radar \
  --radar-prefix demo \
  --verbose
```

Radar collection schema (one document per point):

- `x`, `y`: normalized coordinates covering the blueprint bounds.
- `value`: intensity used for the green/yellow/red gradient (thresholds at 0.33 and 0.66).

Use `--dry-run` to inspect frames locally, `--frames N` to stop after N pushes, and `--min-points/--max-points` to control how many hotspots move around the map.

The Flutter home radar subscribes directly to the `radar` collection and synthesizes the heatmap grid plus zone stats from these per-point docs. When no new points arrive for a few seconds, the service replays the latest cached frames so the UI keeps moving during demos.
