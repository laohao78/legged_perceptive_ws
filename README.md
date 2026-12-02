# legged_perceptive_ws

legged_perceptive 的 Gazebo 复现套件：legged_control + OCS2 + 感知栈，
支持**合成感知 / 实时 D435 感知**和四种地形。

## 目录

```
legged_perceptive_ws/
├── README.md
├── SOURCE.md                 # 所有 src 子仓库的来源/版本/本地改动
├── sources.repos             # vcstool 清单（机器可读）
├── legged_perceptive_demo/   # 脚本、世界、补丁、截图
│   ├── build.sh  run_demo.sh  run_realtime.sh  walk.sh  stop_demo.sh
│   ├── assets/   patches/   docs/   logs/
│   ├── workspace -> ..
│   └── deps -> ../deps
└── .catkin_tools/
```

`src/`、`deps/`、`build/`、`devel/`、`logs/` 都由 `build.sh` 生成，已被 `.gitignore` 忽略。

## 快速开始

```bash
git clone https://github.com/laohao78/legged_perceptive_ws.git
cd legged_perceptive_ws/legged_perceptive_demo

./build.sh                              # 拉取固定版本并编译（幂等）
TERRAIN=stairs ./run_demo.sh            # 合成高程图
TERRAIN=stairs ./run_realtime.sh        # D435 -> elevation_mapping 实时感知

./walk.sh                               # 前进 0.12 m/s，24 s
AUTO_WALK=1 TERRAIN=stairs ./run_realtime.sh
./stop_demo.sh
```

要求：Ubuntu 20.04 + ROS Noetic、可用的 OpenGL/显示（Gazebo/RViz）。

## 来源与本地改动

- 每个子仓库的 URL / 固定 commit / 本地改动见 [SOURCE.md](SOURCE.md)。
- 机器可读清单见 [sources.repos](sources.repos)；`build.sh` 按同一组版本 clone。
- 本地改动**不推送上游**，以 diff 保存在 `legged_perceptive_demo/patches/`，
  由 `build.sh` 用 `git apply` 重放。
- `./verify_repro.sh` 可检查当前 workspace 是否与清单一致。

## 说明

- `PERCEPTION=synthetic`：高程图来自 `MapPublisher`（合成，不是传感器）。
- `PERCEPTION=realtime`：Gazebo D435 → `elevation_mapping` 实时建图。
- 实时感知需要相机俯视（0.35 rad）和 0.8 m 深踏面，否则会卡在第一级。
