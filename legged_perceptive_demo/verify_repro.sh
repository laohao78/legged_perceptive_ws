#!/usr/bin/env bash
# Verify that the workspace matches sources.repos (pinned commits), that local
# patches are applied, and that the expected symlinks exist.
#
#   ./verify_repro.sh
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="${WS:-$(readlink -f "$HERE/workspace" 2>/dev/null || true)}"
[ -n "$WS" ] || WS=/root/gpufree-data/catkin_ws
MANIFEST="$WS/sources.repos"

[ -f "$MANIFEST" ] || { echo "missing $MANIFEST"; exit 1; }

python3 - "$WS" "$MANIFEST" <<'PY'
import os
import subprocess
import sys

import yaml

ws, manifest = sys.argv[1], sys.argv[2]
repos = yaml.safe_load(open(manifest))["repositories"]

# Local changes that are expected on top of the pinned base.
local = {
    "src/legged_perceptive": "legged_perceptive_demo/patches/legged_perceptive.patch",
    "src/legged_control": "legged_perceptive_demo/patches/legged_control.patch",
    # Only the CGAL URL is changed by build.sh; base must be an ancestor.
    "deps/elevation_mapping_cupy": None,
}

bad = 0
for path, spec in sorted(repos.items()):
    expected = spec["version"]
    full = os.path.join(ws, path)
    try:
        head = subprocess.check_output(
            ["git", "-C", full, "rev-parse", "HEAD"],
            text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        print(f"MISSING {path}")
        bad += 1
        continue

    if head == expected:
        print(f"OK      {path:42s} {head[:10]}")
        continue

    ok = False
    try:
        subprocess.check_call(
            ["git", "-C", full, "merge-base", "--is-ancestor", expected, head],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        patch = local.get(path)
        if patch:
            r = subprocess.run(
                ["git", "-C", full, "apply", "--reverse", "--check",
                 os.path.join(ws, patch)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            ok = r.returncode == 0
        elif path in local:
            ok = True
    except subprocess.CalledProcessError:
        ok = False

    if ok:
        print(f"LOCAL   {path:42s} {head[:10]} (base {expected[:10]} + patch)")
    else:
        print(f"DIFF    {path:42s} {head[:10]} expected {expected[:10]}")
        bad += 1

links = {
    "src/kindr": "../deps/kindr",
    "src/cmake_clang_tools": "../deps/cmake_clang_tools",
    "src/convex_plane_decomposition": "../deps/elevation_mapping_cupy/plane_segmentation/convex_plane_decomposition",
    "src/convex_plane_decomposition_msgs": "../deps/elevation_mapping_cupy/plane_segmentation/convex_plane_decomposition_msgs",
    "src/convex_plane_decomposition_ros": "../deps/elevation_mapping_cupy/plane_segmentation/convex_plane_decomposition_ros",
    "src/grid_map_filters_rsl": "../deps/elevation_mapping_cupy/plane_segmentation/grid_map_filters_rsl",
    "src/cgal5_catkin": "../deps/elevation_mapping_cupy/plane_segmentation/cgal5_catkin",
}
for link, target in links.items():
    full = os.path.join(ws, link)
    if os.path.islink(full) and os.readlink(full) == target:
        print(f"LINK    {link:42s} -> {target}")
    elif os.path.exists(full):
        print(f"LINK?   {link:42s} (exists, not the expected symlink)")
        bad += 1
    else:
        print(f"NOSYM   {link:42s} (missing)")
        bad += 1

print()
print("ALL OK" if bad == 0 else f"{bad} mismatch(es)")
sys.exit(1 if bad else 0)
PY
