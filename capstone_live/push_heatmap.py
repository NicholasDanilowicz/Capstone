from datetime import datetime
import time, math
from google.cloud import firestore
from google.oauth2 import service_account

KEY_PATH = "/Users/max/keys/gymsight-admin.json"  # your service account file
PROJECT_ID = "gymsight-34788"

creds = service_account.Credentials.from_service_account_file(KEY_PATH)
db = firestore.Client(project=PROJECT_ID, credentials=creds)

ROWS, COLS = 32, 24  # << 32x24

def make_frame(tick: int):
    # smooth moving hotspot using sin/cos
    vals = []
    # hotspot center moves over time
    cx = (COLS - 1) * (0.5 + 0.45 * math.sin(tick * 0.12))
    cy = (ROWS - 1) * (0.5 + 0.45 * math.cos(tick * 0.10))
    for r in range(ROWS):
        for c in range(COLS):
            # distance from moving hotspot
            dist2 = (r - cy) ** 2 + (c - cx) ** 2
            # base + gaussian bump
            v = 20 + 70 * math.exp(-dist2 / (0.5 * ROWS))  # tweak spread with denominator
            vals.append(round(v, 2))
    return vals

TARGET_DOC = "006wFcslRtkKtQHXQJj8"


if __name__ == "__main__":
    doc = db.collection("heatmap").document(TARGET_DOC)
    for t in range(600):
        payload = {
            "rows": ROWS,
            "cols": COLS,
            "data": make_frame(t),
            "ts": datetime.utcnow().isoformat() + "Z",
            "source": "python_admin",
        }
        doc.set(payload)
        print("pushed frame", t)
        time.sleep(0.3)
