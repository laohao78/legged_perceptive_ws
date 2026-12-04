# legged_perceptive 地形复现

支持两种感知来源、四种地形：

- `PERCEPTION=synthetic`（默认）：`MapPublisher` 合成高程图
- `PERCEPTION=realtime`：Gazebo D435 深度相机 → `elevation_mapping` 实时建图
- `TERRAIN=flat|step|plum|stairs`

```
/root/gpufree-data/catkin_ws/
├── src/                          # catkin 源码空间
│   ├── legged_perceptive/        # 原仓库（description / interface / controllers）
│   ├── legged_control/
│   ├── ocs2/
│   ├── grid_map/
│   ├── elevation_mapping/
│   ├── kindr/ kindr_ros/ message_logger/
│   ├── realsense_gazebo_plugin/  # ROS1 分支
│   ├── cmake_clang_tools -> ../deps/cmake_clang_tools
│   └── convex_plane_decomposition* -> ../deps/elevation_mapping_cupy/...
├── deps/                         # 源码依赖（hpp-fcl / pinocchio / CGAL / kindr / cupy）
├── legged_perceptive_demo/
│   ├── build.sh  run_demo.sh  run_realtime.sh  walk.sh  stop_demo.sh
│   ├── assets/       # flat/step/plum/stairs world + world.launch + rviz
│   ├── patches/      # 本地改动 diff（legged_perceptive / legged_control）
│   ├── docs/         # 截图
│   ├── logs/
│   ├── workspace -> ..
│   └── deps -> ../deps
├── build/  devel/  logs/  .catkin_tools/
└── mainuse.md
```

---

## 快速开始

```bash
cd /root/gpufree-data/catkin_ws/legged_perceptive_demo

./build.sh                        # 首次；幂等

# 合成感知（默认）
TERRAIN=stairs ./run_demo.sh
# 实时感知（D435 -> elevation_mapping）
TERRAIN=stairs ./run_realtime.sh
# 等价于：PERCEPTION=realtime TERRAIN=stairs ./run_demo.sh

# 前进
./walk.sh                 # 0.12 m/s，24 s
./walk.sh 0.10 30

# 自动走
AUTO_WALK=1 TERRAIN=stairs ./run_realtime.sh

# 停止
./stop_demo.sh
```

`run_demo.sh` 会依次启动：Gazebo 地形、地图来源、`odom→base` TF、控制器栈、
`trot` 步态、`joint_state_controller`、`perceptive_controller`、
`robot_state_publisher`、RViz、`rqt_robot_steering`。

---

## 地形

| TERRAIN | 地形 |
|---|---|
| `flat` | 平地 |
| `step` | 单级 0.10 m 平台 |
| `plum` | 5 个梅花桩（0.32 m 方桩，0.10 m 高） |
| `stairs` | 作者同款：4 级 0.10 m 台阶（0.8 m 深、1.6 m 宽）+ 1.3×2.0 m 顶层（0.40 m） |

`TERRAIN` 同时选择 `assets/$TERRAIN.world` 和地图节点的 `_terrain`，保证物理/感知一致。

> 实时感知需要 0.8 m 深踏面：0.5 m 时机器人会卡在第一级（名义落脚点还没越过下一级，
> 前腿已顶到立面）。

---

## 实时感知（PERCEPTION=realtime）

```
Gazebo D435 插件
  /front_camera/depth/color/points  (10 Hz, 1280x720)
        │
elevation_mapping（使用控制器的 /pose 和 base→camera TF）
  /elevation_mapping/elevation_map_raw
        │
convex_plane_decomposition_ros
  /convex_plane_decomposition_ros/planar_terrain
        │
perceptive_controller
```

关键点：

- 相机挂载：`base` 前方 0.36 m、高 0.02 m，**向下俯仰 0.35 rad**；水平安装会看不到近处台阶。
- 位姿来源：控制器 `legged_estimation` 自己发布 `/pose` 和 `/odom`（200 Hz）。
  demo 不再发布 `/pose`，TF 节点改为订阅控制器的 `/odom`，保证 RViz、高程图、控制器同一坐标系。
- `elevation_mapping` 的局部地图 5×5 m，分辨率 0.03 m；相机点云经 TF 变换到 `odom`。
- 依赖：`kindr`、`kindr_ros`、`message_logger`、`realsense_gazebo_plugin`（ROS1 `melodic-devel`）。

实测（`TERRAIN=stairs`）：机器人从 z=0.26 连续爬到顶层 z=0.70：

```
x=0.74 z=0.415   x=1.64 z=0.507   x=2.54 z=0.604   x=3.41 z=0.703
```

截图：[docs/realtime_stairs.png](docs/realtime_stairs.png)

---

## 交互控制（rqt_robot_steering）

默认随栈启动（`ENABLE_RQT_STEERING=0` 可关闭）：

- Topic `/cmd_vel`，`linear.x` 前进/后退，`angular.z` 转向，`Stop` 停止。
- 它持续发布滑条值（包括 0）。`cmd_vel_relay.py` 会过滤连续 0，只把真正的操作转发到
  `/cmd_vel_relay`，所以**不会再把 goal 覆盖掉**。
- `AUTO_WALK` 不再需要特意关闭 rqt。

## 目标导航（/move_base_simple/goal）

`goal_to_cmd_vel.py` 把 goal 转成 cmd_vel 执行：先朝向目标 → 前进 → 到点后原地转到目标 yaw。

- 原因：OCS2 的 goal-pose 参考在大角度 yaw 上有 90° 局部极小（-180 容易停在 -90），
  而 cmd_vel 的角速度跟踪是稳定的（实测原地可稳定转 180°）。
- 目标点会可视化为绿色球（`/goal_marker`），到达后自动删除。
- 线速度不是固定的：`linear.x = clamp(0.8 * distance, min, max)`。
  默认 `0.10..0.30 m/s`，可用环境变量调：
  `MAX_LINEAR_SPEED=0.15 MIN_LINEAR_SPEED=0.05 ./run_demo.sh`；
  `MAX_ANGULAR_SPEED`、`ROTATE_IN_PLACE_ANGLE` 同理。
- 转弯策略：航向误差大于 `ROTATE_IN_PLACE_ANGLE`（默认 0.8 rad ≈46°）时先原地转，
  否则**边走边转**；到达位置后原地对齐最终 yaw。
- 支持 RViz 的 2D Nav Goal；`/cmd_vel` 仍然经过 `cmd_vel_relay`。
- 发 goal 示例：`rostopic pub -1 /move_base_simple/goal ...`（frame `odom`）。

---

## 上游修改（build.sh 自动应用）

1. `legged_control`：
   - `legged_unitree_description/urdf/robot.xacro` 的 `mesh_path` → `package://`（RViz）。
   - `TargetTrajectoriesPublisher`：goal yaw 用 atan2 提取、最短路径归一化、速度前馈。
2. `legged_perceptive`：
   - `robot.xacro` 启用 D435（俯仰 0.35 rad）。
   - `MapPublisher.cpp` 支持 `~terrain`。
   - `GlobalMapAccumulator.cpp`：累积全局高程图。
   - `PerceptiveLeggedReferenceManager.cpp`：yaw 展开到当前分支、地图外目标不写 NaN。
   - `load_controller.launch`：目标节点订阅 `/cmd_vel_relay`。
3. `cgal5_catkin/CMakeLists.txt`：CGAL 5.3 使用本地 tarball。
4. `/opt/ros/noetic/share/realsense2_description/meshes/t265.stl`：生成占位网格。

---

## 固定版本

| 仓库 | 版本 |
|---|---|
| legged_perceptive | master `0d42e40` + 地形/D435 补丁 |
| legged_control | `848597c` + mesh 路径补丁 |
| ocs2 | `164c26b` |
| pinocchio / hpp-fcl | `2.5.1` / `1.6.0`（leggedrobotics fork） |
| grid_map / elevation_mapping | ANYbotics `be3bbc9` / `f4b082c` |
| kindr / kindr_ros / message_logger | `2a169fe` / `7c0f4c1` / `546eccd` |
| realsense_gazebo_plugin | `49ab134`（melodic-devel） |
| elevation_mapping_cupy | `00bbe01`（仅 plane_segmentation） |

---

## 已知问题

- **必须 `trot`**：`reference.info` 默认 STANCE；脚本已自动切换。
- **高台阶 QP 不稳定**：`swingHeight=0.08`；0.16 m 曾触发 qpOASES 崩溃，本场景用 0.10 m。
- **实时感知相机要俯视**：水平安装时近处地面/台阶不在视场，会停在第一级。
- **RViz 分辨率变化可能退出**：重新启动即可。

---

## 停止

```bash
./stop_demo.sh
# 或 run_demo.sh 终端 Ctrl+C
```
