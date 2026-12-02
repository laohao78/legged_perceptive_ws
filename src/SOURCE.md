# src/ 来源说明

`src/` 是 catkin 源码空间，由多个独立 git 仓库组成。顶层 `catkin_ws` 仓库只记录
它们的 commit（gitlink），各仓库保留自己的 `.git`。本文件说明每个条目的来源、
固定版本和本地改动；机器可读版本见仓库根目录的 `sources.repos`（vcstool 格式）。

`legged_perceptive_demo/build.sh` 会按下面的版本克隆并应用补丁。

---

## 目录条目

| 路径 | 上游 | 固定 commit | 本地改动 |
|---|---|---|---|
| `legged_perceptive/` | https://github.com/qiayuanl/legged_perceptive.git | `0d42e40` | `a222cb3`：MapPublisher 支持 `~terrain`；启用 D435（俯仰 0.35） |
| `legged_control/` | https://github.com/qiayuanl/legged_control.git | `848597c` | `b214e9a`：`mesh_path` → `package://` |
| `ocs2/` | https://github.com/leggedrobotics/ocs2.git | `164c26b` | 无 |
| `ocs2_robotic_assets/` | https://github.com/leggedrobotics/ocs2_robotic_assets.git | `b126d00` | 无 |
| `grid_map/` | https://github.com/ANYbotics/grid_map.git | `be3bbc9` | 无 |
| `elevation_mapping/` | https://github.com/ANYbotics/elevation_mapping.git | `f4b082c` | 无 |
| `kindr/` | https://github.com/ANYbotics/kindr.git | `2a169fe` | 无（symlink → `../deps/kindr`） |
| `kindr_ros/` | https://github.com/ANYbotics/kindr_ros.git | `7c0f4c1` | 无 |
| `message_logger/` | https://github.com/ANYbotics/message_logger.git | `546eccd` | 无 |
| `realsense_gazebo_plugin/` | https://github.com/pal-robotics/realsense_gazebo_plugin.git | `49ab134`（`melodic-devel`） | 无 |
| `cmake_clang_tools` | https://github.com/leggedrobotics/cmake_clang_tools.git | `ba3bab0` | 无（symlink → `../deps/cmake_clang_tools`） |
| `convex_plane_decomposition/` | leggedrobotics/elevation_mapping_cupy 的 `plane_segmentation/` | `00bbe01` | 无 |
| `convex_plane_decomposition_msgs/` | 同上 | `00bbe01` | 无 |
| `convex_plane_decomposition_ros/` | 同上 | `00bbe01` | 无 |
| `grid_map_filters_rsl/` | 同上 | `00bbe01` | 无 |
| `cgal5_catkin/` | 同上 | `00bbe01` | CGAL URL 改本地 tarball（本地提交 `7043c34`） |

> `convex_plane_decomposition*`、`grid_map_filters_rsl`、`cgal5_catkin` 是指向
> `deps/elevation_mapping_cupy/plane_segmentation/` 的**符号链接**，`src/` 下没有
> 单独的文件副本。

---

## deps/（顶层 .gitignore 忽略，仅构建用）

| 路径 | 上游 | 版本 |
|---|---|---|
| `deps/hpp-fcl/` | https://github.com/leggedrobotics/hpp-fcl.git | `8be41cb`（1.6.0） |
| `deps/pinocchio/` | https://github.com/leggedrobotics/pinocchio.git | `b86197e`（2.5.1） |
| `deps/kindr/` | https://github.com/ANYbotics/kindr.git | `2a169fe`（同时软链到 `src/kindr`） |
| `deps/elevation_mapping_cupy/` | https://github.com/leggedrobotics/elevation_mapping_cupy.git | `00bbe01` + 本地 `7043c34` |
| `deps/cmake_clang_tools/` | https://github.com/leggedrobotics/cmake_clang_tools.git | `ba3bab0` |
| `deps/cgal_v5.3.tar.gz` | CGAL v5.3 release | 通过 gh-proxy 下载 |

`hpp-fcl` 和 `pinocchio` 编译安装到 `/usr/local`（OCS2 固定使用 leggedrobotics fork）。

---

## 本地补丁

上游仓库里已提交的本地改动也能在 `legged_perceptive_demo/patches/` 找到：

- `MapPublisher.terrain.cpp` — 可选地形（flat/step/plum/stairs）
- `robot_perceptive.xacro` — 启用 D435，挂载俯仰 0.35 rad

另外 `build.sh` 会就地修改：

- `legged_control/.../robot.xacro`：`mesh_path` → `package://`
- `cgal5_catkin/CMakeLists.txt`：CGAL URL → 本地 tarball
- `/opt/ros/noetic/.../t265.stl`：补一个占位网格

---

## 使用

```bash
# 从 sources.repos 一键拉取（可选；build.sh 也会自己 clone）
python3 -m pip install vcstool   # 或 sudo apt install python3-vcstool
vcs import < /root/gpufree-data/catkin_ws/sources.repos

# 然后正常构建
cd /root/gpufree-data/catkin_ws/legged_perceptive_demo
./build.sh
```

- `sources.repos` 固定的是**上游 base commit**；本地补丁由 `build.sh` 应用。
- 顶层 `catkin_ws` 仓库只记录这些仓库的 commit（gitlink），不包含文件内容。
- 换版本：改 `sources.repos`/`build.sh` 里的 SHA，重新 `./build.sh`。
