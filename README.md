# legged_perceptive workspace

## 布局

```
catkin_ws/
├── src/                      # catkin 源码空间
│   ├── legged_perceptive/    # 主项目（独立 git 仓库）
│   ├── legged_control/       # 依赖（独立 git 仓库，已 pin 版本）
│   ├── ocs2/
│   ├── ocs2_robotic_assets/
│   ├── grid_map/
│   ├── elevation_mapping/
│   ├── cmake_clang_tools -> ../deps/cmake_clang_tools
│   └── convex_plane_decomposition* -> ../deps/elevation_mapping_cupy/...
├── deps/                     # 仅构建用的源码依赖（被 .gitignore 忽略）
├── legged_perceptive_demo/   # 复现脚本、场景、补丁、截图、日志
├── build/ devel/ logs/       # catkin 产物（被忽略）
└── .catkin_tools/            # catkin 配置
```

`src/` 下的第三方仓库各自保留自己的 `.git`，在顶层仓库中作为 **gitlink**
记录其 commit（不是普通子模块，没有 `.gitmodules`）。本地修改已经提交在各自的仓库里。

`deps/` 被忽略：hpp-fcl、pinocchio、CGAL tarball、elevation_mapping_cupy
都可以由 `legged_perceptive_demo/build.sh` 重新获取/编译。

## 本地修改

| 仓库 | 修改 |
|---|---|
| `src/legged_perceptive` | `test/MapPublisher.cpp` 支持 `~terrain` 参数（flat/step/plum/stairs） |
| `src/legged_control` | `robot.xacro` 的 `mesh_path` 改为 `package://`（RViz 显示） |
| `deps/elevation_mapping_cupy` | `cgal5_catkin` 使用本地 CGAL 5.3 tarball |

补丁同时存放在 `legged_perceptive_demo/patches/`。

## 使用

```bash
cd legged_perceptive_demo
./build.sh        # 依赖 + 编译（幂等）
./run_demo.sh     # 默认梅花桩；Ctrl+C 停止
TERRAIN=stairs ./run_demo.sh   # 作者同款多级台阶
# TERRAIN=flat|step|plum|stairs
./walk_plum.sh    # 自动走梅花桩
./stop_demo.sh    # 强制清理
```

注意：

- 不切 `trot` 时机器人只会原地蹭（脚本已自动切）。
- 高程图来自 `MapPublisher` 的合成地图，不是 Gazebo 传感器实时建图。
- `elevation_mapping` 未编译（需要 kindr/kindr_ros），演示链路不依赖它。
