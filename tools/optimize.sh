#!/bin/sh
# Shrinks the heavy Rodin exports (about 1M triangles each) in assets/raw
# into light, mobile-friendly GLBs in assets/models. Runs in CI.
set -e
mkdir -p assets/models
for f in assets/raw/*.glb; do
  [ -e "$f" ] || continue
  n=$(basename "$f")
  echo "optimizing $n"
  npx -y gltfpack -i "$f" -o "assets/models/$n" -si 0.03 -se 0.1 -noq
  ls -la "assets/models/$n"
done
# rerun
