#!/usr/bin/env python3
"""Add words to MY TYPE's dictionary as auto words (MY TYPE must be quit).
Usage: add_words.py word1 word2 ...   Words already there (any case) are skipped."""
import json, os, sys, uuid
from datetime import datetime, timezone
p = os.path.join(os.environ.get("MYTYPE_HOME") or os.path.expanduser("~/Library/Application Support/MY TYPE"), "dictionary.json")
d = json.load(open(p)) if os.path.exists(p) else []
have = {w["text"].lower() for w in d}
now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
added = []
for t in sys.argv[1:]:
    if t.lower() not in have:
        d.append({"id": str(uuid.uuid4()).upper(), "text": t, "auto": True, "added": now}); have.add(t.lower()); added.append(t)
json.dump(d, open(p, "w"), ensure_ascii=False)
print(f"加了 {len(added)} 个：", "、".join(added))
