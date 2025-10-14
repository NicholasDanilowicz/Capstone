import os, time, random
from datetime import datetime
from google.cloud import firestore

# Path to your Firebase service account key file
os.environ["GOOGLE_APPLICATION_CREDENTIALS"] = "/Users/max/keys/gymsight-admin.json"

db = firestore.Client()
doc = db.collection("heatmap").document("current")

ROWS, COLS = 8, 8

def make_frame(tick: int):
    frame = []
    for r in range(ROWS):
        for c in range(COLS):
            # random heat values with a “moving hotspot”
            val = 50 + 40 * random.random() + 10 * (1 if (r + c + tick) % 7 == 0 else 0)
            frame.append(round(val, 2))
    return frame

if __name__ == "__main__":
    for t in range(300):  # stream 300 frames (~5 min)
        payload = {
            "rows": ROWS,
            "cols": COLS,
            "data": make_frame(t),
            "ts": datetime.utcnow().isoformat() + "Z",
            "source": "python_admin"
        }
        doc.set(payload)
        print(f"🔥 pushed frame {t}")
        time.sleep(1.5)
