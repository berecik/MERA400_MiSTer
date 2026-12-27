#!/usr/bin/env python3
# make_db.py: makes db.json for the MiSTer Downloader from the newest file in releases/ and the script that fetches the PROM and CROOK-5.
# Run it after adding a release. The ID must never change. Never overwrite an old release: a new date is a new file.
import glob, hashlib, json, os, time

ID = "berecik/MERA400_MiSTer"
URL = f"https://raw.githubusercontent.com/{ID}/main/"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def entry(path, **extra):
    data = open(os.path.join(ROOT, path), "rb").read()
    return {"hash": hashlib.md5(data).hexdigest(), "size": len(data), "url": URL + path, **extra}


core = os.path.basename(sorted(glob.glob(ROOT + "/releases/MERA400_*.rbf"))[-1])
db = {
    "v": 1,
    "db_id": ID,
    "timestamp": int(time.time()),
    "files": {
        "_Computer/" + core: entry("releases/" + core, tangle=["mera400_core"]),
        "Scripts/get_mera400_files.sh": entry("get_mera400_files.sh"),
    },
    "folders": {"_Computer": {}, "Scripts": {}, "games": {}, "games/MERA400": {}},
}
with open(ROOT + "/db.json", "w") as f:
    f.write(json.dumps(db, indent=1) + "\n")
print(core)
