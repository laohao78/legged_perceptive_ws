# legged_perceptive 梅花桩复现

四个部分都收在 `/root/gpufree-data/catkin_ws/` 下：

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
│   ├── build.sh  run_demo.sh  walk_plum.sh  stop_demo.sh
│   ├── assets/       # plum.launch / plum.world / odom_base_tf.py / rviz_perc.rviz
│   ├── patches/      # MapPublisher.plum.cpp
│   ├── docs/         # 截图
│   ├── logs/         # 运行日志
│   ├── workspace -> ..
│   └── deps -> ../deps
├── build/  devel/  logs/  .catkin_tools/
└── mainuse.md
```

- `legged_perceptive` 放在 `src/` 下，是标准 catkin 布局。
- `deps` 保留在 workspace 根目录；只把需要的 catkin 包（cgal5、convex_plane_decomposition*、
  grid_map_filters_rsl、cmake_clang_tools）符号链接进 `src/`，因为整个
  `elevation_mapping_cupy`（含 CUDA/Python 包）不能直接构建。
- 演示目录里的 `workspace` / `deps` 也是符号链接，脚本用 `readlink -f` 解析。

---

## 快速开始

```bash
cd /root/gpufree-data/catkin_ws/legged_perceptive_demo

./build.sh        # 第一次；重复执行也安全
./run_demo.sh     # 启动全部组件，Ctrl+C 停止

# 另开终端走桩
./walk_plum.sh            # 0.12 m/s，24 s
./walk_plum.sh 0.10 30    # 自定义速度/时长

# 启动后自动走
AUTO_WALK=1 ./run_demo.sh

# 清理残留
./stop_demo.sh
```

`run_demo.sh` 会：

1. 启动 `assets/plum.world`（5 个 0.32×0.32×0.10 m 方桩）
2. 启动 `grid_map_publisher` 合成高程图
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

- 与 `walk_plum.sh` 同时运行会互相覆盖；
- `AUTO_WALK=1` 时脚本会跳过 rqt；
- 显式关闭：`ENABLE_RQT_STEERING=0 ./run_demo.sh`。

---

## 链路

```
plum.world (Gazebo)
      │
grid_map_publisher（合成高程图，写死）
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

> **高程图不是 Gazebo 感知出来的**：`MapPublisher.cpp` 里手写了 5 个方桩；
> 物理桩是按同样坐标手动放进 `plum.world` 的。真正实时计算的是平面分割、
> 凸区域、落脚点、碰撞球和 MPC/WBC。

---

## 上游修改（build.sh 自动应用）

1. `legged_unitree_description/urdf/robot.xacro`
   `mesh_path` 改为 `package://...`，否则 RViz 打不开 DAE、机器人不显示。
2. `legged_perceptive_controllers/test/MapPublisher.cpp`
   改为梅花桩地图（`patches/MapPublisher.plum.cpp`）。
3. `elevation_mapping_cupy/.../cgal5_catkin/CMakeLists.txt`
   CGAL 5.3 改为本地 tarball（GitHub codeload 直连基本不通）。
4. `/opt/ros/noetic/share/realsense2_description/meshes/t265.stl`
   apt 包缺该网格，脚本生成同尺寸占位 STL（否则控制器初始化失败）。

---

## 固定版本

| 仓库 | 版本 |
|---|---|
| legged_perceptive | master `0d42e40` |
| legged_control | `848597c` |
| ocs2 | `164c26b` |
| pinocchio (leggedrobotics) | `2.5.1` |
| hpp-fcl (leggedrobotics) | `1.6.0` |
| grid_map (ANYbotics) | `be3bbc9` |
| elevation_mapping (ANYbotics) | `f4b082c` |
| elevation_mapping_cupy | `00bbe01`（仅 plane_segmentation） |

---

## 已知问题

- **必须 `trot`**：`reference.info` 默认 STANCE，四脚不摆动。脚本已自动切换。
- **0.16 m 台阶会触发 QP 不稳定**：`swingHeight=0.08` 且平地调参，台阶边缘
  qpOASES 可能报 working-set 上限甚至崩溃；本场景用 0.10 m 桩，已验证稳定。
- **高程图是合成的**：要真实感知需给仿真加深度相机/Livox 插件并接
  `elevation_mapping`。
- **RViz 分辨率变化可能退出**：重新 `./run_demo.sh` 即可。

---

## 停止

```bash
./stop_demo.sh
# 或在 run_demo.sh 的终端按 Ctrl+C
```
