#!/usr/bin/env bash
# Stop everything started by run_demo.sh (precise process matches).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PATTERNS=(
  "sleep 100000"
  "bin/rosmaster"
  "bin/roslaunch"
  "gazebo_ros/gzserver"
  "gazebo_ros/gzclient"
  "legged_perceptive_controllers/grid_map_publisher"
  "legged_perceptive_controllers/global_map_accumulator"
  "odom_base_tf.py"
  "cmd_vel_relay.py"
  "goal_to_cmd_vel.py"
  "legged_robot_gait_command"
  "robot_state_publisher"
  "bin/rviz"
  "rqt_robot_steering"
  "convex_plane_decomposition_ros_node"
  "elevation_mapping/elevation_mapping"
  "point_cloud_manager"
  "livox_lidar"
  "lib/controller_manager/controller_manager"
)

for p in "${PATTERNS[@]}"; do
  pkill -f "$p" 2>/dev/null || true
done

rm -f "$HERE/logs/gait.fifo" 2>/dev/null || true

sleep 1
left=$(pgrep -af "bin/rosmaster|gazebo_ros/gzserver|bin/roslaunch|bin/rviz" 2>/dev/null | grep -v pgrep || true)
if [ -n "$left" ]; then
  echo "[stop] still running:"
  echo "$left"
else
  echo "[stop] clean"
fi
