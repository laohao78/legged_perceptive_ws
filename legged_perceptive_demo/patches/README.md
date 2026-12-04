# 本地改动（不会上传上游）

这些是相对于 `src/SOURCE.md` 中固定 base commit 的本地改动，**不推送到任何上游仓库**。
`build.sh` 会用 `git apply` 把它们应用到固定版本上，因此 **patch 文件是权威来源**；
子仓库里的本地 commit 只是为了方便查看，重新 clone 后会消失。

| 文件 | 仓库 | base commit | 内容 |
|---|---|---|---|
| `legged_perceptive.patch` | `src/legged_perceptive` | `0d42e40` | `MapPublisher` 地形选择；启用 D435（俯仰 0.35）；全局高程图累积节点 |
| `legged_control.patch` | `src/legged_control` | `848597c` | `mesh_path` → `package://`；goal 的 yaw 提取与最短路径修复 |

另外两个修改是**构建期**的，不适合做成静态 patch：

- `cgal5_catkin/CMakeLists.txt` 的 CGAL URL：`build.sh` 改写为 `$DEPS/cgal_v5.3.tar.gz`
  （路径依赖具体环境）。
- `/opt/ros/noetic/share/realsense2_description/meshes/t265.stl`：`build.sh` 生成占位网格。

## 查看 / 应用

```bash
cd /root/gpufree-data/catkin_ws

# 统计改动
git -C src/legged_perceptive apply --stat legged_perceptive_demo/patches/legged_perceptive.patch

# 检查是否能干净应用（在 base 上）
git -C src/legged_perceptive apply --check legged_perceptive_demo/patches/legged_perceptive.patch

# 手动应用
git -C src/legged_perceptive apply legged_perceptive_demo/patches/legged_perceptive.patch
```

## 重新生成

子仓库已经处于「base + 本地改动」状态时：

```bash
cd /root/gpufree-data/catkin_ws
git -C src/legged_perceptive diff 0d42e40 > legged_perceptive_demo/patches/legged_perceptive.patch
git -C src/legged_control    diff 848597c > legged_perceptive_demo/patches/legged_control.patch
```
