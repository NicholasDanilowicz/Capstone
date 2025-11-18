# Capstone Live

Flutter client plus tooling for streaming AFC gym heatmap activity into Firebase.

## Heatmap Pipeline Overview

1. An IR camera (MLX90640, AMG8833, or similar) produces a grid of temperature readings.
2. `tools/ir_heatmap_uploader.py` normalizes each frame, attaches metadata, and writes it to `heatmap/current` in Firestore.
3. The Flutter app listens to the document via `HeatmapService`, renders the blueprint, and updates the zone stats.

## Python Heatmap Uploader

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
