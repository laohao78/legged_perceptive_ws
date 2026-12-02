# legged_perceptive workspace

## 布局

```
catkin_ws/
├── src/                      # catkin 源码空间
│   ├── legged_perceptive/    # 主项目（独立 git 仓库）
│   ├── legged_control/       # 依赖（独立 git 仓库，已 pin 版本）
│   ├── ocs2/  ocs2_robotic_assets/
│   ├── grid_map/  elevation_mapping/
│   ├── kindr/  kindr_ros/  message_logger/
│   ├── realsense_gazebo_plugin/   # ROS1 melodic-devel
│   ├── cmake_clang_tools -> ../deps/cmake_clang_tools
│   └── convex_plane_decomposition* -> ../deps/elevation_mapping_cupy/...
├── deps/                     # 仅构建用的源码依赖（被 .gitignore 忽略）
├── legged_perceptive_demo/   # 复现脚本、场景、补丁、截图、日志
├── build/ devel/ logs/       # catkin 产物（被忽略）
└── .catkin_tools/
```

`src/` 下的第三方仓库各自保留 `.git`，顶层仓库用 **gitlink** 记录 commit。
每个子目录的来源、固定版本和本地改动见 [src/SOURCE.md](src/SOURCE.md)；
机器可读清单见 [sources.repos](sources.repos)（vcstool 格式）。

`deps/` 被忽略：hpp-fcl、pinocchio、kindr、CGAL tarball、elevation_mapping_cupy
都由 `legged_perceptive_demo/build.sh` 重新获取/编译。

## 本地修改

| 仓库 | 修改 |
|---|---|
| `src/legged_perceptive` | `MapPublisher.cpp` 支持 `~terrain`；`robot.xacro` 启用 D435（俯仰 0.35） |
| `src/legged_control` | `robot.xacro` 的 `mesh_path` 改为 `package://`（RViz） |
| `deps/elevation_mapping_cupy` | `cgal5_catkin` 使用本地 CGAL 5.3 tarball |

这些本地改动**不会推送到上游**；权威形式是 `legged_perceptive_demo/patches/*.patch`
（统一 diff，`build.sh` 用 `git apply` 重放）。详见
[patches/README.md](legged_perceptive_demo/patches/README.md)。

## 使用

```bash
cd legged_perceptive_demo
./build.sh                       # 依赖 + 编译（幂等）

TERRAIN=stairs ./run_demo.sh           # 合成高程图
TERRAIN=stairs ./run_realtime.sh       # D435 -> elevation_mapping 实时感知

./walk.sh                        # 前进 0.12 m/s，24 s
AUTO_WALK=1 TERRAIN=stairs ./run_realtime.sh
./stop_demo.sh
```

注意：

- 不切 `trot` 时机器人只会原地蹭（脚本已自动切）。
- `PERCEPTION=synthetic`：高程图来自 `MapPublisher`，不是传感器；
  `PERCEPTION=realtime`：Gazebo D435 → `elevation_mapping` 实时建图。
- 实时感知需要相机俯视（0.35 rad）和 0.8 m 深踏面，否则会卡在第一级。
