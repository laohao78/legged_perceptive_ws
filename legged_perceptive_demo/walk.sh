#!/usr/bin/env bash
# Walk forward over the selected terrain (step / plum / stairs / flat).
# Usage: ./walk.sh [speed_mps] [duration_s]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="${WS:-$(readlink -f "$HERE/workspace" 2>/dev/null || true)}"
[ -n "$WS" ] || WS=/root/gpufree-data/catkin_ws
SPEED="${1:-0.12}"
DURATION="${2:-24}"

set +u
source /opt/ros/noetic/setup.bash
source "$WS/devel/setup.bash"
set -u

echo "[walk] speed=${SPEED} m/s, duration=${DURATION}s"
timeout "$DURATION" rostopic pub -r 20 /cmd_vel geometry_msgs/Twist \
  "{linear: {x: $SPEED}, angular: {z: 0.0}}" >/dev/null 2>&1 || true
rostopic pub -1 /cmd_vel geometry_msgs/Twist \
  "{linear: {x: 0.0}, angular: {z: 0.0}}" >/dev/null 2>&1 || true
echo "[walk] stopped"
