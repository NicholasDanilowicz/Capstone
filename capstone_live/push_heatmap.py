from datetime import datetime
import time, random
from google.cloud import firestore
from google.oauth2 import service_account

KEY_PATH = "/Users/max/keys/gymsight-admin.json"   # <- your service account file
PROJECT_ID = "gymsight-34788"

creds = service_account.Credentials.from_service_account_file(KEY_PATH)
db = firestore.Client(project=PROJECT_ID, credentials=creds)

ROWS, COLS = 8, 8

def make_frame(tick: int):
    vals = []
    for r in range(ROWS):
        for c in range(COLS):
            v = 50 + 40*random.random() + 10*((r + c + tick) % 7 == 0)
            vals.append(round(float(v), 2))
    return vals

if __name__ == "__main__":
    doc = db.collection("heatmap").document("current")
    for t in range(300):
        payload = {
            "rows": ROWS,
            "cols": COLS,
            "data": make_frame(t),
            "ts": datetime.utcnow().isoformat() + "Z",
            "source": "python_admin",
        }
        doc.set(payload)
        print("pushed frame", t)
        time.sleep(1.5)
