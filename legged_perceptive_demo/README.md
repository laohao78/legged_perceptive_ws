# legged_perceptive 地形复现

一套脚本，按 `TERRAIN` 参数选择地形（Gazebo 世界 + 合成高程图同步切换）。

```
/root/gpufree-data/catkin_ws/
├── src/                          # catkin 源码空间
│   ├── legged_perceptive/        # 原仓库（description / interface / controllers）
│   ├── legged_control/
│   ├── ocs2/
│   ├── grid_map/
│   ├── elevation_mapping/
│   ├── cmake_clang_tools -> ../deps/cmake_clang_tools
│   └── convex_plane_decomposition* -> ../deps/elevation_mapping_cupy/...
├── deps/                         # 源码依赖（hpp-fcl / pinocchio / CGAL / elevation_mapping_cupy）
├── legged_perceptive_demo/       # 本套脚本、场景、补丁、截图、日志
│   ├── README.md
│   ├── build.sh  run_demo.sh  walk.sh  stop_demo.sh
│   ├── assets/       # flat/step/plum/stairs .world + world.launch + rviz_perc.rviz
│   ├── patches/      # MapPublisher.terrain.cpp
│   ├── docs/         # 截图
│   ├── logs/         # 运行日志
│   ├── workspace -> ..
│   └── deps -> ../deps
├── build/  devel/  logs/  .catkin_tools/
└── mainuse.md
```

- `legged_perceptive` 放在 `src/` 下，是标准 catkin 布局。
- `deps` 保留在 workspace 根目录；只把需要的 catkin 包（cgal5、convex_plane_decomposition*、
  grid_map_filters_rsl、cmake_clang_tools）符号链接进 `src/`。
- 演示目录里的 `workspace` / `deps` 也是符号链接，脚本用 `readlink -f` 解析。

---

## 地形选择

`TERRAIN=flat|step|plum|stairs`，默认 `plum`：

| TERRAIN | 地形 | 说明 |
|---|---|---|
| `flat` | 平地 | 只验证站立/行走 |
| `step` | 单级台阶 | 0.10 m 高平台（x 0.5–1.1, y ±0.5） |
| `plum` | 梅花桩 | 5 个 0.32 m 方桩，交替左右，高 0.10 m |
| `stairs` | **作者同款多级地形** | 4 级 0.10 m 台阶（每级 0.5 m 深、1.6 m 宽）+ 2×2 m 顶层平台（0.40 m） |

`run_demo.sh` 同时把参数传给：

- Gazebo：`assets/$TERRAIN.world`
- 地图节点：`grid_map_publisher _terrain:=$TERRAIN`

所以物理地形和感知高程图始终一致。

---

## 快速开始

```bash
cd /root/gpufree-data/catkin_ws/legged_perceptive_demo

./build.sh                # 第一次；重复执行也安全

# 作者同款多级台阶
TERRAIN=stairs ./run_demo.sh

# 或其它地形
./run_demo.sh             # 默认梅花桩
TERRAIN=step ./run_demo.sh
TERRAIN=flat ./run_demo.sh

# 另开终端前进
./walk.sh                 # 0.12 m/s，24 s
./walk.sh 0.10 30         # 自定义速度/时长

# 启动后自动走
AUTO_WALK=1 TERRAIN=stairs ./run_demo.sh

# 清理
./stop_demo.sh
```

`run_demo.sh` 会：

1. 启动 `assets/$TERRAIN.world`
2. 启动 `grid_map_publisher _terrain:=$TERRAIN`（合成高程图）
3. 启动 `odom→base` TF 转发
4. 加载 `perceptive_controller`
5. 通过 FIFO 给 C++ 步态节点喂 **`trot`**（必须，默认是 STANCE）
6. 启动 `joint_state_controller`、`perceptive_controller`
7. 设置 `robot_description`（兼容绝对网格路径）
8. 启动 `robot_state_publisher`、RViz、`rqt_robot_steering`

---

## 交互控制（rqt_robot_steering）

默认随栈启动（`ros-noetic-rqt-robot-steering`）：

- Topic：`/cmd_vel`
- `linear.x`：前进/后退（m/s）
- `angular.z`：转向（rad/s）
- `Stop`：停止

它按固定频率**持续发布**当前滑条值：

- 与 `walk.sh` 同时运行会互相覆盖；
- `AUTO_WALK=1` 时脚本会跳过 rqt；
- 显式关闭：`ENABLE_RQT_STEERING=0 ./run_demo.sh`。

---

## 链路

```
assets/$TERRAIN.world (Gazebo)
      │
grid_map_publisher _terrain:=$TERRAIN（合成高程图）
      │ /elevation_mapping/elevation_map_raw
      ▼
convex_plane_decomposition_ros（实时）
      │ filtered_map / planar_terrain / boundaries
      ▼
perceptive_controller（OCS2 NMPC + WBC）
      │ /foot_placement, /sphere_markers
      ▼
RViz
```

> **高程图不是 Gazebo 感知出来的**：`MapPublisher.cpp` 按 `_terrain` 参数生成
> 与 `.world` 对应的写死地形。真正实时计算的是平面分割、凸区域、落脚点、
> 碰撞球和 MPC/WBC。要真实感知需给仿真加传感器插件并接 `elevation_mapping`。

---

## 上游修改（build.sh 自动应用）

1. `legged_unitree_description/urdf/robot.xacro`
   `mesh_path` 改为 `package://...`，否则 RViz 打不开 DAE、机器人不显示。
2. `legged_perceptive_controllers/test/MapPublisher.cpp`
   支持 `~terrain` 参数（`flat/step/plum/stairs`），补丁在
   `patches/MapPublisher.terrain.cpp`。
3. `elevation_mapping_cupy/.../cgal5_catkin/CMakeLists.txt`
   CGAL 5.3 改为本地 tarball。
4. `/opt/ros/noetic/share/realsense2_description/meshes/t265.stl`
   apt 包缺该网格，脚本生成同尺寸占位 STL。

---

## 固定版本

| 仓库 | 版本 |
|---|---|
| legged_perceptive | master `0d42e40` + 本地地形补丁 |
| legged_control | `848597c` + 本地 mesh 路径补丁 |
| ocs2 | `164c26b` |
| pinocchio (leggedrobotics) | `2.5.1` |
| hpp-fcl (leggedrobotics) | `1.6.0` |
| grid_map (ANYbotics) | `be3bbc9` |
| elevation_mapping (ANYbotics) | `f4b082c` |
| elevation_mapping_cupy | `00bbe01`（仅 plane_segmentation） |

---

## 已知问题

- **必须 `trot`**：`reference.info` 默认 STANCE，四脚不摆动。脚本已自动切换。
- **高台阶会触发 QP 不稳定**：`swingHeight=0.08` 且平地调参；0.16 m 曾导致
  qpOASES working-set 上限甚至崩溃。`stairs` 用 0.10 m 级高，已验证。
- **高程图是合成的**：要真实感知需加深度相机/Livox 插件。
- **RViz 分辨率变化可能退出**：重新 `./run_demo.sh` 即可。

---

## 停止

```bash
./stop_demo.sh
# 或在 run_demo.sh 的终端按 Ctrl+C
```
