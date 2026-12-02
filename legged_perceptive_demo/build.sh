#!/usr/bin/env bash
# Build the whole legged_perceptive + legged_control + OCS2 workspace with the
# versions and patches used by this demo. Idempotent: existing pieces are kept.
#
# Usage:
#   ./build.sh
#   SKIP_APT=1 ./build.sh        # don't run apt
#   WS=... DEPS=... ./build.sh
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="${WS:-$(readlink -f "$HERE/workspace" 2>/dev/null || true)}"
[ -n "$WS" ] || WS=/root/gpufree-data/catkin_ws
DEPS="${DEPS:-$(readlink -f "$HERE/deps" 2>/dev/null || true)}"
[ -n "$DEPS" ] || DEPS=/root/gpufree-data/deps
SRC="$WS/src"
JOBS="${JOBS:-16}"
CGAL_TGZ="$DEPS/cgal_v5.3.tar.gz"
CGAL_URL="https://gh-proxy.org/https://github.com/CGAL/cgal/archive/refs/tags/v5.3.tar.gz"

log() { echo "[build] $*"; }
mkdir -p "$SRC" "$DEPS"

[ -f /opt/ros/noetic/setup.bash ] || {
  echo "[build] ROS Noetic is required (Ubuntu 20.04): /opt/ros/noetic/setup.bash not found"
  exit 1
}
set +u
source /opt/ros/noetic/setup.bash
set -u

# ---------------------------------------------------------------- apt deps
APT_PKGS=(
  build-essential cmake git pkg-config curl
  libeigen3-dev libboost-all-dev liburdfdom-dev liburdfdom-headers-dev
  liboctomap-dev libassimp-dev libcgal-dev libtinyxml2-dev libblas-dev liblapack-dev
  python3-catkin-tools
  ros-noetic-sensor-filters
  ros-noetic-realsense2-description
  ros-noetic-robot-body-filter
  ros-noetic-rqt-robot-steering
  ros-noetic-image-transport
  ros-noetic-camera-info-manager
)
if [ "${SKIP_APT:-0}" != 1 ]; then
  if [ "$(id -u)" = 0 ]; then
    log "installing apt dependencies"
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y "${APT_PKGS[@]}"
  else
    log "not root; install manually: sudo apt install ${APT_PKGS[*]}"
  fi
fi

# ------------------------------------------------- hpp-fcl + pinocchio forks
if ! pkg-config --exists hpp-fcl; then
  log "building hpp-fcl 1.6.0"
  cd "$DEPS"
  [ -d hpp-fcl/.git ] || git clone --depth 1 https://github.com/leggedrobotics/hpp-fcl.git hpp-fcl
  cd hpp-fcl
  git submodule update --init --recursive --depth 1
  cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DBUILD_PYTHON_INTERFACE=OFF -DBUILD_TESTING=OFF
  cmake --build build -j"$JOBS"
  cmake --install build
  ldconfig
else
  log "hpp-fcl already installed: $(pkg-config --modversion hpp-fcl)"
fi

if ! pkg-config --exists pinocchio; then
  log "building pinocchio 2.5.1"
  cd "$DEPS"
  [ -d pinocchio/.git ] || git clone --depth 1 https://github.com/leggedrobotics/pinocchio.git pinocchio
  cd pinocchio
  git submodule update --init --recursive --depth 1
  cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DBUILD_PYTHON_INTERFACE=OFF -DBUILD_TESTING=OFF \
        -DBUILD_WITH_COLLISION_SUPPORT=ON -DBUILD_WITH_URDF_SUPPORT=ON \
        -DBUILD_WITH_AUTODIFF_SUPPORT=OFF -DBUILD_WITH_CODEGEN_SUPPORT=OFF
  cmake --build build -j"$JOBS"
  cmake --install build
  ldconfig
else
  log "pinocchio already installed: $(pkg-config --modversion pinocchio)"
fi

# ------------------------------------------------------------------- clones
clone_pin() {  # name url sha dest
  local name=$1 url=$2 sha=$3 dest=$4
  if [ -d "$dest/.git" ]; then
    log "$name present ($(git -C "$dest" rev-parse --short HEAD))"
    return
  fi
  log "cloning $name @ ${sha:0:10}"
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin "$url"
  git -C "$dest" fetch -q --depth 1 origin "$sha"
  git -C "$dest" checkout -q FETCH_HEAD
}

clone_pin legged_control https://github.com/qiayuanl/legged_control.git \
  848597c7192c3c00ecef126ff535d00eecb179b2 "$SRC/legged_control"
clone_pin ocs2 https://github.com/leggedrobotics/ocs2.git \
  164c26b46bed5d24cd03d90588db8980d03a4951 "$SRC/ocs2"
clone_pin ocs2_robotic_assets https://github.com/leggedrobotics/ocs2_robotic_assets.git \
  b126d00d55f1e67905c3c1516995466df6873c5c "$SRC/ocs2_robotic_assets"
clone_pin grid_map https://github.com/ANYbotics/grid_map.git \
  be3bbc9afbcebd6a5cadcb091211916a79d3dc14 "$SRC/grid_map"
clone_pin elevation_mapping https://github.com/ANYbotics/elevation_mapping.git \
  f4b082c64a3e660980da53b33c7936a8f2a2ea22 "$SRC/elevation_mapping"
clone_pin elevation_mapping_cupy https://github.com/leggedrobotics/elevation_mapping_cupy.git \
  00bbe01e3b6041f9f3eb86997637becd725a5291 "$DEPS/elevation_mapping_cupy"

# Realtime perception: kindr (CMake/catkin dual), kindr_ros, message_logger,
# and the ROS1 RealSense Gazebo plugin.
clone_pin kindr https://github.com/ANYbotics/kindr.git \
  2a169fed81b7b832559fb6100fac8c9c190d2b69 "$DEPS/kindr"
ln -sfn ../deps/kindr "$SRC/kindr"
clone_pin kindr_ros https://github.com/ANYbotics/kindr_ros.git \
  7c0f4c10a92d0897cdcce09af79c3d25150801a8 "$SRC/kindr_ros"
clone_pin message_logger https://github.com/ANYbotics/message_logger.git \
  546eccd4dcfbff2ac95092d93c3ceff1ef78261f "$SRC/message_logger"
clone_pin realsense_gazebo_plugin https://github.com/pal-robotics/realsense_gazebo_plugin.git \
  49ab134fa517280bb8393e715173dc631ccc2557 "$SRC/realsense_gazebo_plugin"

if [ ! -e "$SRC/cmake_clang_tools" ]; then
  log "cloning cmake_clang_tools"
  git clone --depth 1 https://github.com/leggedrobotics/cmake_clang_tools.git "$SRC/cmake_clang_tools"
fi
if [ ! -e "$SRC/legged_perceptive" ]; then
  log "cloning legged_perceptive"
  git clone --depth 1 https://github.com/qiayuanl/legged_perceptive.git "$SRC/legged_perceptive"
fi

if [ -d "$SRC/elevation_mapping_cupy" ]; then
  log "WARNING: $SRC/elevation_mapping_cupy exists and duplicates plane_segmentation packages."
  log "         Move it out of src/ (it is used from $DEPS)."
fi

# Plane segmentation packages live inside elevation_mapping_cupy
EMC="$DEPS/elevation_mapping_cupy/plane_segmentation"
for p in convex_plane_decomposition convex_plane_decomposition_msgs \
         convex_plane_decomposition_ros grid_map_filters_rsl cgal5_catkin; do
  ln -sfn "$EMC/$p" "$SRC/$p"
done

# ------------------------------------------------------------ CGAL 5.3 local
if [ ! -s "$CGAL_TGZ" ] || ! gzip -t "$CGAL_TGZ" 2>/dev/null; then
  log "downloading CGAL 5.3 (~150 MB) through gh-proxy"
  curl -L --retry 5 --retry-delay 2 --max-time 900 -sS -o "$CGAL_TGZ" "$CGAL_URL"
fi
gzip -t "$CGAL_TGZ"
log "patching cgal5_catkin to use $CGAL_TGZ"
python3 - "$EMC/cgal5_catkin/CMakeLists.txt" "$CGAL_TGZ" <<'PY'
import re, sys
path, tgz = sys.argv[1], sys.argv[2]
s = open(path).read()
s = re.sub(r'(\n\s*URL\s+)[^\n]+',
           lambda m: m.group(1) + 'file://' + tgz, s, count=1)
open(path, 'w').write(s)
PY

# ------------------------------------- placeholder t265 mesh (apt pkg lacks it)
T265=/opt/ros/noetic/share/realsense2_description/meshes/t265.stl
if [ ! -f "$T265" ] && [ -d "$(dirname "$T265")" ]; then
  if [ "$(id -u)" = 0 ]; then
    log "creating placeholder $T265"
    python3 - "$T265" <<'PY'
import sys
hx, hy, hz = 0.054, 0.01225, 0.00625
v = {0:(-hx,-hy,-hz),1:(hx,-hy,-hz),2:(hx,hy,-hz),3:(-hx,hy,-hz),
     4:(-hx,-hy,hz),5:(hx,-hy,hz),6:(hx,hy,hz),7:(-hx,hy,hz)}
f = [(0,2,1),(0,3,2),(4,5,6),(4,6,7),(0,1,5),(0,5,4),
     (1,2,6),(1,6,5),(2,3,7),(2,7,6),(3,0,4),(3,4,7)]
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
out = []
for tri in f:
    p = [v[i] for i in tri]
    n = cross(sub(p[1],p[0]), sub(p[2],p[0]))
    l = (n[0]**2+n[1]**2+n[2]**2)**0.5
    n = tuple(x/l for x in n)
    out += ["solid t265", "  facet normal %.6f %.6f %.6f" % n, "    outer loop"]
    out += ["      vertex %.6f %.6f %.6f" % q for q in p]
    out += ["    endloop", "  endfacet", "endsolid t265"]
open(sys.argv[1], 'w').write("\n".join(out) + "\n")
PY
  else
    log "WARNING: cannot create $T265 as non-root; the controller needs this file."
  fi
fi

# ------------------------------------------------------- patches to packages
XACRO="$SRC/legged_control/legged_examples/legged_unitree/legged_unitree_description/urdf/robot.xacro"
if [ -f "$XACRO" ]; then
  log "patching $XACRO (mesh_path -> package://)"
  python3 - "$XACRO" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('value="$(find legged_unitree_description)/meshes/$(arg robot_type)"',
              'value="package://legged_unitree_description/meshes/$(arg robot_type)"')
open(p, 'w').write(s)
PY
fi

PERC_XACRO="$SRC/legged_perceptive/legged_perceptive_description/urdf/robot.xacro"
if [ -f "$PERC_XACRO" ] && ! grep -q 'rpy="0 0.35 0"' "$PERC_XACRO"; then
  log "patching $PERC_XACRO (enable D435, pitch 0.35)"
  cp "$HERE/patches/robot_perceptive.xacro" "$PERC_XACRO"
fi

MAP_PUB="$SRC/legged_perceptive/legged_perceptive_controllers/test/MapPublisher.cpp"
if [ -f "$MAP_PUB" ] && ! grep -q "Terrain selection" "$MAP_PUB"; then
  log "patching MapPublisher.cpp (selectable terrain map)"
  cp "$HERE/patches/MapPublisher.terrain.cpp" "$MAP_PUB"
fi

# -------------------------------------------------------------- catkin build
log "configuring catkin workspace"
cd "$WS"
[ -d .catkin_tools ] || catkin init
catkin config --extend /opt/ros/noetic --cmake-args -DCMAKE_BUILD_TYPE=RelWithDebInfo

log "building OCS2"
catkin build ocs2_legged_robot_ros ocs2_self_collision_visualization \
             ocs2_sphere_approximation -j"$JOBS"
log "building legged_control"
catkin build legged_controllers legged_gazebo legged_unitree_description -j"$JOBS"
log "building realtime perception deps"
catkin build kindr kindr_ros message_logger realsense_gazebo_plugin \
             elevation_mapping -j"$JOBS"

log "building perception stack"
catkin build legged_perceptive_interface legged_perceptive_controllers \
             legged_perceptive_description -j"$JOBS"

log "done. Next: ./run_demo.sh"
