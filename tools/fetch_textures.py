#!/usr/bin/env python3
"""Download CC0 textures from Poly Haven (https://polyhaven.com/license) at 1k: colour, OpenGL normal, roughness."""
import json, os, sys, urllib.request
IDS = sys.argv[1:]
OUT = "assets/textures"
os.makedirs(OUT, exist_ok=True)
MAPS = {"Diffuse": "diff", "nor_gl": "nor", "Rough": "rough"}
for tid in IDS:
    files = json.load(urllib.request.urlopen(f"https://api.polyhaven.com/files/{tid}"))
    for key, short in MAPS.items():
        if key not in files:
            print("missing", tid, key); continue
        url = files[key]["1k"]["jpg"]["url"]
        dst = f"{OUT}/{tid}_{short}.jpg"
        urllib.request.urlretrieve(url, dst)
        print(dst, os.path.getsize(dst))
open(f"{OUT}/LICENSE.txt", "w").write("Textures in this folder are from Poly Haven (polyhaven.com) and licensed CC0 (public domain).\n")
