#!/usr/bin/env bash
# Launch Gazebo terrain + elevation-map test source + perceptive MPC/WBC
# controller + robot_state_publisher + RViz + rqt_robot_steering.
#
# Usage:
#   ./run_demo.sh                       # TERRAIN defaults to plum
#   TERRAIN=stairs ./run_demo.sh        # author-style multi-level terrain
#   TERRAIN=flat|step|plum|stairs ./run_demo.sh
#   PERCEPTION=realtime TERRAIN=stairs ./run_demo.sh   # D435 -> elevation_mapping
#   AUTO_WALK=1 TERRAIN=stairs ./run_demo.sh   # also walk forward
#   FORCE=1 ./run_demo.sh               # stop an old ROS stack first
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="${WS:-$(readlink -f "$HERE/workspace" 2>/dev/null || true)}"
[ -n "$WS" ] || WS=/root/gpufree-data/catkin_ws
ROBOT_TYPE="${ROBOT_TYPE:-a1}"
DISPLAY="${DISPLAY:-:20}"
LOG_DIR="${LOG_DIR:-$HERE/logs}"
TERRAIN="${TERRAIN:-plum}"
PERCEPTION="${PERCEPTION:-synthetic}"   # synthetic | realtime
WORLD="$HERE/assets/$TERRAIN.world"
mkdir -p "$LOG_DIR"
case "$PERCEPTION" in
  synthetic|realtime) ;;
  *) echo "[demo] PERCEPTION must be synthetic or realtime"; exit 1 ;;
esac
if [ ! -f "$WORLD" ]; then
  echo "[demo] unknown TERRAIN=$TERRAIN"
  echo "[demo] available: $(ls "$HERE"/assets/*.world 2>/dev/null | xargs -n1 basename | sed 's/\.world$//' | tr '\n' ' ')"
  exit 1
fi
SPAWN_Z="${SPAWN_Z:-}"
if [ -z "$SPAWN_Z" ]; then
  # stones start on a 0.25 m block; spawn with leg clearance.
  if [ "$TERRAIN" = stones ]; then SPAWN_Z=0.7; else SPAWN_Z=0.4; fi
fi

[ -f /opt/ros/noetic/setup.bash ] || { echo "[demo] ROS Noetic not found"; exit 1; }
[ -f "$WS/devel/setup.bash" ] || { echo "[demo] workspace not built: $WS/devel/setup.bash"; exit 1; }

set +u
source /opt/ros/noetic/setup.bash
source "$WS/devel/setup.bash"
set -u
export ROBOT_TYPE

if rosnode list >/dev/null 2>&1; then
  if [ "${FORCE:-0}" = 1 ]; then
    "$HERE/stop_demo.sh" || true
    sleep 2
  else
    echo "[demo] a ROS master is already running."
    echo "[demo] run ./stop_demo.sh, or use FORCE=1 $0"
    exit 1
  fi
fi

PIDS=()
cleanup() {
  trap - EXIT INT TERM
  echo
  echo "[demo] stopping..."
  for pid in "${PIDS[@]:-}"; do kill "$pid" 2>/dev/null || true; done
  rm -f "$LOG_DIR/gait.fifo" 2>/dev/null || true
  # Deliberately do NOT call the global stop_demo.sh here: if an older
  # run_demo exits late, a global pkill would kill a newer demo's master.
  # Use ./stop_demo.sh manually if anything lingers.
}
trap cleanup EXIT INT TERM

echo "[demo] launching Gazebo terrain: $TERRAIN ($WORLD)"
roslaunch "$HERE/assets/world.launch" world_file:="$WORLD" spawn_z:="$SPAWN_Z" > "$LOG_DIR/gazebo.log" 2>&1 &
PIDS+=($!)

echo "[demo] waiting for robot + terrain"
ready=0
for _ in $(seq 1 60); do
  if timeout 3 rostopic echo -n1 /gazebo/model_states 2>/dev/null | grep -q "a1"; then
    ready=1
    break
  fi
  sleep 1
done
if [ "$ready" != 1 ]; then
  echo "[demo] Gazebo did not come up; see $LOG_DIR/gazebo.log"
  exit 1
fi

echo "[demo] starting perception ($PERCEPTION), TF relay, controller stack"
if [ "$PERCEPTION" = synthetic ]; then
  rosrun legged_perceptive_controllers grid_map_publisher _terrain:="$TERRAIN" \
    _layout_file:="$HERE/assets/stones.csv" > "$LOG_DIR/map.log" 2>&1 &
  PIDS+=($!)
else
  echo "[demo] realtime: D435 point cloud -> elevation_mapping -> convex decomposition"
fi
python3 "$HERE/assets/odom_base_tf.py" > "$LOG_DIR/tf.log" 2>&1 &
PIDS+=($!)
python3 "$HERE/assets/cmd_vel_relay.py" > "$LOG_DIR/cmd_vel_relay.log" 2>&1 &
PIDS+=($!)
python3 "$HERE/assets/goal_to_cmd_vel.py" \
  _min_linear_speed:=${MIN_LINEAR_SPEED:-0.1} \
  _max_linear_speed:=${MAX_LINEAR_SPEED:-0.3} \
  _max_angular_speed:=${MAX_ANGULAR_SPEED:-1.5} \
  _rotate_in_place_angle:=${ROTATE_IN_PLACE_ANGLE:-0.8} \
  > "$LOG_DIR/goal_to_cmd_vel.log" 2>&1 &
PIDS+=($!)
roslaunch legged_perceptive_controllers load_controller.launch > "$LOG_DIR/controller.log" 2>&1 &
PIDS+=($!)
rosrun legged_perceptive_controllers global_map_accumulator > "$LOG_DIR/global_map.log" 2>&1 &
PIDS+=($!)

# load_controller.launch starts an interactive gait node that spins on EOF.
# Wait for /gaitCommandFile, stop that node, then feed "trot" through a FIFO to
# a C++ gait node. (The controller's GaitReceiver uses a UDP transport hint;
# a rospy `rostopic pub` does not reach it.)
for _ in $(seq 1 30); do
  [ -n "$(rosparam get /gaitCommandFile 2>/dev/null || true)" ] && break
  sleep 1
done
for _ in $(seq 1 10); do
  rosnode kill /legged_robot_gait_command >/dev/null 2>&1 || true
  sleep 0.3
done

# In synthetic mode only MapPublisher may write /elevation_mapping/elevation_map_raw.
if [ "$PERCEPTION" = synthetic ]; then
  for _ in $(seq 1 10); do
    rosnode kill /elevation_mapping >/dev/null 2>&1 || true
    sleep 0.3
  done
fi

echo "[demo] selecting trot gait"
GAIT_FIFO="$LOG_DIR/gait.fifo"
rm -f "$GAIT_FIFO"
mkfifo "$GAIT_FIFO"
sleep 100000 > "$GAIT_FIFO" &
PIDS+=($!)
rosrun ocs2_legged_robot_ros legged_robot_gait_command < "$GAIT_FIFO" > "$LOG_DIR/gait.log" 2>&1 &
PIDS+=($!)
printf 'trot\n' > "$GAIT_FIFO" &

echo "[demo] waiting for perceptive_controller"
loaded=0
for _ in $(seq 1 90); do
  out=$(timeout 8 rosservice call /controller_manager/list_controllers 2>/dev/null || true)
  if echo "$out" | grep -q perceptive_controller; then
    loaded=1
    break
  fi
  sleep 1
done
if [ "$loaded" != 1 ]; then
  echo "[demo] controller did not load; see $LOG_DIR/controller.log"
  exit 1
fi

echo "[demo] starting joint_state_controller"
rosparam set /controllers/joint_state_controller/type joint_state_controller/JointStateController
rosparam set /controllers/joint_state_controller/publish_rate 100
timeout 15 rosrun controller_manager controller_manager load controllers/joint_state_controller >/dev/null 2>&1 || true
timeout 15 rosrun controller_manager controller_manager start controllers/joint_state_controller >/dev/null 2>&1 || true

# Start the robot description/TF and the controller before waiting for the
# realtime map: elevation_mapping needs base->camera TF, and the controller
# publishes /pose only while it is running.
WS="$WS" python3 - <<'PY'
import os, rospy
rospy.init_node('demo_robot_description', anonymous=True)
desc = rospy.get_param('/legged_robot_description')
prefix = os.path.join(os.environ['WS'], 'src/legged_control/legged_examples/legged_unitree/legged_unitree_description')
desc = desc.replace(prefix, 'file://' + prefix)
rospy.set_param('/robot_description', desc)
PY
rosrun robot_state_publisher robot_state_publisher > "$LOG_DIR/rsp.log" 2>&1 &
PIDS+=($!)

echo "[demo] starting perceptive_controller"
timeout 15 rosservice call /controller_manager/switch_controller "{start_controllers: ['controllers/perceptive_controller'], stop_controllers: [], strictness: 0, start_asap: false, timeout: 0.0}" >/dev/null 2>&1 || true

if [ "$PERCEPTION" = realtime ]; then
  echo "[demo] waiting for realtime elevation map / planar terrain"
  terrain_ok=0
  for _ in $(seq 1 90); do
    if timeout 4 rostopic echo -n1 /convex_plane_decomposition_ros/planar_terrain >/dev/null 2>&1; then
      terrain_ok=1
      break
    fi
    sleep 1
  done
  [ "$terrain_ok" = 1 ] || echo "[demo] WARNING: no planar_terrain yet; check camera / elevation_mapping"
fi

echo "[demo] starting RViz"
DISPLAY="$DISPLAY" rviz -d "$HERE/assets/rviz_perc.rviz" > "$LOG_DIR/rviz.log" 2>&1 &
PIDS+=($!)

# Interactive steering sliders (publishes geometry_msgs/Twist on /cmd_vel).
# It publishes continuously, so skip it for AUTO_WALK to avoid fighting it.
if [ "${ENABLE_RQT_STEERING:-1}" = 1 ]; then
  if [ -x /opt/ros/noetic/lib/rqt_robot_steering/rqt_robot_steering ]; then
    echo "[demo] starting rqt_robot_steering (topic /cmd_vel)"
    DISPLAY="$DISPLAY" rosrun rqt_robot_steering rqt_robot_steering > "$LOG_DIR/rqt_steering.log" 2>&1 &
    PIDS+=($!)
  else
    echo "[demo] rqt_robot_steering not installed; skipping"
  fi
fi

sleep 3
echo "[demo] active controllers:"
rosservice call /controller_manager/list_controllers 2>/dev/null | grep -E "name:|state:" | head -8 || true

if [ "${AUTO_WALK:-0}" = 1 ]; then
  echo "[demo] AUTO_WALK=1: walking on terrain=$TERRAIN"
  sleep 2
  "$HERE/walk.sh"
fi

echo "[demo] running. Ctrl+C to stop. Logs: $LOG_DIR"
wait
