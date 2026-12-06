# ros2-devbox

面向 **ROS 2（Humble）+ Modern C++（17/20）** 的一键式 Docker DevContainer 开发盒子，与 [`ros2-cpp-template`](https://github.com/imjustfrank/ros2-cpp-template) 配套使用。

它通过统一命令行工具 `rosbox` 将“宿主机轻量 VSCode + 容器内完整工具链”封装为**零侵入**体验：无需在宿主机折腾 ROS 2 与编译器，也无需向业务代码仓提交 `.devcontainer/` 配置，即可在 macOS（Apple Silicon）与 Linux（x86_64）上获得开箱即用的原生多架构研发与质检环境。

## 特性一览

- **零污染、零侵入**：宿主机仅需 VSCode + Docker（macOS 推荐 OrbStack）；`rosbox open` 通过受管垫片（shim）动态拉起 DevContainer，不改动业务仓库 Git 工作区。
- **双层原生多架构镜像**：GitHub Actions 持续构建并发布 `linux/amd64` 与 `linux/arm64` 双架构镜像至 GHCR，告别跨架构模拟编译卡顿。
- **工具链开箱即用**：内置 ROS 2 Humble、GCC 11、CMake 3.28.3、Ninja、`ccache`、`clangd`、`clang-format`、`clang-tidy`、`iwyu`、`doxygen`、GoogleTest / Google Benchmark、`pre-commit` 与 `gitlint`，原生满足 `make check` 全量质检门禁。

## 三步快速上手

### 1. 一键安装 `rosbox`（Day 1）

确保本机已安装 Docker（macOS 推荐 [OrbStack](https://orbstack.dev/)）与 VSCode，然后执行：

```bash
curl -fsSL https://raw.githubusercontent.com/imjustfrank/ros2-devbox/main/install.sh | bash
```

安装完成后可运行 `rosbox doctor` 校验 Docker、VSCode 桥梁插件与镜像就绪状态。

### 2. 打开已有项目，或初始化新 ROS 2 工作区

```bash
# 方式 A：零侵入打开任意已有 C++ / ROS 2 项目（默认当前目录）
rosbox open /path/to/your-project

# 方式 B：快速创建一个标准 ROS 2 + C++ 验证工作区并打开
rosbox init my_ros2_ws
rosbox open my_ros2_ws
```

也可以不启动 VSCode，直接在同款容器内进入终端或执行单条构建/质检命令：

```bash
rosbox shell /path/to/your-project -- make check
```

### 3. 保持工具与镜像同步

```bash
rosbox update
```

自动同步 `ros2-devbox` 最新配置并拉取 GHCR 最新镜像，团队成员始终保持环境一致。

## `rosbox` 命令速查

| 命令 | 说明 |
| :--- | :--- |
| `rosbox open [dir]` | 以零侵入 DevContainer 模式在 VSCode 中打开指定目录（默认当前目录） |
| `rosbox shell [dir] [-- cmd]` | 进入挂载指定目录的容器交互终端，或直接执行单条命令后退出 |
| `rosbox init <dir>` | 基于内置模板初始化一个标准 ROS 2 + C++ 工作区 |
| `rosbox update` | 更新本地 `ros2-devbox` 并拉取 GHCR 最新镜像 |
| `rosbox build [--all]` | 本地构建 `rosbox:humble`（底座缺失时自动构建 `rosbox-base:humble`；`--all` 强制全量构建） |
| `rosbox test` | 在本地拉起容器运行端到端自测（支持 `--pull` / `--build` / `--build-dev` / `--quick` / `--project <dir>`） |
| `rosbox ls` | 查看当前由 `rosbox` 管理的容器与镜像状态 |
| `rosbox clean [--all] [--force]` | 清理已停止的受管容器与历史垫片（`--force` 含运行中容器，`--all` 额外清理悬空镜像层） |
| `rosbox doctor` | 一键体检宿主机 Docker、VSCode CLI、桥梁插件、SSH Agent 与镜像状态 |
| `rosbox uninstall` | 卸载 `rosbox` 命令及本地受管目录（不影响用户业务代码） |

## 工作原理

```mermaid
flowchart LR
    GHA["GitHub Actions (Buildx amd64 + arm64)"] --> GHCR["GHCR (rosbox-base:humble -> rosbox:humble)"]
    GHCR -->|docker pull| CLI["rosbox CLI (宿主机命令与受管垫片)"]
    CLI -->|动态生成 shim 配置| VSC["VSCode DevContainer (零侵入挂载业务目录)"]
    VSC --> DEV["容器内研发闭环 (ROS 2 / clangd / GDB / make check)"]
```

两层预构建镜像说明：

- **`ghcr.io/imjustfrank/rosbox-base:humble`**：稳定运行与编译底座（Ubuntu 22.04 + GCC 11 + CMake 3.28.3 + ROS 2 Humble + `clangd` / `clang-format` / `gdb` / `ccache` + 常用运维排障工具）。
- **`ghcr.io/imjustfrank/rosbox:humble`**：纯工具研发与质检层（**不 `COPY` 任何业务源码**，追加 `clang-tidy`、`iwyu`、`libclang-common-13-dev`、`doxygen`、`libgtest-dev`、`libbenchmark-dev`、`pre-commit`、`gitlint`）。

## 仓库目录概览

```text
ros2-devbox/
├── install.sh           # 一键安装入口脚本
├── bin/                 # rosbox 主 CLI 可执行脚本
├── docker/              # Dockerfile.base 与 Dockerfile.develop 两层镜像定义
├── config/              # devcontainer.template.json 与宿主机/容器配置模板
├── templates/           # rosbox init 使用的 ROS 2 + C++ 示例工作区模板
├── scripts/             # 本地构建（build_image.sh）、自测（test.sh）与宿主机插件初始化脚本
├── .github/             # GitHub Actions 多架构镜像自动构建发布流水线
└── docs/                # 架构设计、插件实践、快捷键与排障文档
```

## 深入文档

- [架构设计与环境边界](docs/architecture.md)：四层职责划分、双架构构建、零侵入垫片机制与内网离线适配。
- [VSCode 插件体系与实战技巧](docs/plugins-and-tips.md)：`clangd` 选型、大仓排除配置、GDB 调试、AI 合规建议与配置同步。
- [常用快捷键速查](docs/shortcuts.md)：macOS 与 Linux / Windows 键位对照及 CLion 迁移建议。
- [高频问题排查 FAQ](docs/faq.md)：`clangd` 报错、GDB `ptrace`、SSH Agent 转发、GHCR 登录与离线构建排查。
