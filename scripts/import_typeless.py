#!/usr/bin/env python3
"""Copy Typeless history into MY TYPE (read-only on Typeless).

Usage: import_typeless.py <copy of typeless.db> [MY TYPE folder]
Run it on a copy of ~/Library/Application Support/Typeless/typeless.db,
with MY TYPE quit. Entries already there (same id) are kept as they are.
"""
import json, os, sqlite3, sys, uuid
from datetime import datetime, timezone

db = sys.argv[1]
home = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser("~/Library/Application Support/MY TYPE")
out = os.path.join(home, "history.json")

MODES = {"voice_transcript": "dictate", "voice_translation": "translate", "voice_command": "ask"}

def iso(s):
    d = datetime.fromisoformat(s.replace("Z", "+00:00")).astimezone(timezone.utc)
    return d.strftime("%Y-%m-%dT%H:%M:%SZ")  # Swift .iso8601 takes no fractions

c = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
rows = c.execute("select id, status, mode, refined_text, duration, created_at from history_v2").fetchall()

new = []
for id_, status, mode, text, dur, created in rows:
    text = (text or "").strip()
    if status == "error": st = "failed"
    elif status == "completed" and text: st = "ok"
    else: st = "silent"
    e = {"id": str(uuid.UUID(id_)).upper(), "date": iso(created), "mode": MODES.get(mode, "dictate"),
         "status": st, "text": text, "raw": text, "seconds": float(dur or 0), "app": "", "bundle": ""}
    if st == "failed": e["error"] = "Typeless 那时没完成"
    new.append(e)

old = []
if os.path.exists(out):
    with open(out) as f: old = json.load(f)
    os.replace(out, out + ".before-typeless")
have = {e["id"].upper() for e in old}
merged = old + [e for e in new if e["id"] not in have]
merged.sort(key=lambda e: e["date"], reverse=True)
os.makedirs(home, exist_ok=True)
with open(out, "w") as f: json.dump(merged, f, ensure_ascii=False)
print(f"Typeless {len(new)} 条，原有 {len(old)} 条，合并后 {len(merged)} 条")
