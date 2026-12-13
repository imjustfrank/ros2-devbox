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
curl -fsSL https://raw.githubusercontent.com/imjustfrank/ros2-devbox/main/scripts/install.sh | bash
```

安装完成后可运行 `rosbox doctor` 校验 Docker、VSCode 桥梁插件与镜像就绪状态。

### 2. 打开任意 ROS 2 / C++ 项目

```bash
# 零侵入打开本地单包或多包仓库（不传路径时默认打开内置示例 src/example_cpp）
rosbox open /path/to/your-project
```

`rosbox open` 会将你的目录映射到容器内的 `/workspace/src/<目录名>`，并直接打开 `/workspace`；容器内已预置通用 `Makefile`，打开集成终端即可直接运行：

```bash
make        # 等价于 make build（colcon build + Ninja + ccache + compile_commands.json）
make test   # 运行 colcon test
make clean  # 清理容器内 build / install / log（绝不污染宿主机 Git 仓）
```

### 3. 保持工具与镜像同步

```bash
rosbox update
```

自动同步 `ros2-devbox` 最新配置并拉取 GHCR 最新镜像，团队成员始终保持环境一致。

## `rosbox` 命令速查

| 命令 | 说明 |
| :--- | :--- |
| `rosbox open [dir]` | 将指定目录映射到容器 `/workspace/src/<目录名>` 并以零侵入 DevContainer 模式在 VSCode 中打开（默认 `ros2-devbox/src/example_cpp`） |
| `rosbox update` | 更新本地 `ros2-devbox` 并拉取 GHCR 最新镜像 |
| `rosbox build [--all]` | 本地构建 `rosbox:humble`（底座缺失时自动构建 `rosbox-base:humble`；`--all` 强制全量构建） |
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
├── Makefile             # 宿主机统一入口（make install / image / open / test / doctor）
├── .dockerignore        # 白名单模式，仅放行镜像构建所需文件，防止缓存失效
├── bin/                 # rosbox 主 CLI 可执行脚本
├── docker/              # 镜像定义与容器内骨架（Dockerfile.base、Dockerfile.develop、workspace.mk）
├── devcontainer/        # 容器启动配置与插件清单（devcontainer.template.json）
├── vscode/              # VSCode 编辑器配置（settings.json / tasks.json / launch.json）
├── scripts/             # 宿主机侧脚本集中管理（install / build_image / install_host_extensions / test）
├── src/                 # 内置验证用 ROS 2 示例源码（example_cpp）
├── .github/             # GitHub Actions 多架构镜像自动构建发布流水线
└── docs/                # 项目设计、架构边界、插件实践、快捷键与排障文档
```

## 深入文档

- [项目设计文档](docs/design.md)：设计目的、目录结构与职责、解耦设计原因及快速使用方式。
- [容器内 VSCode 插件清单与评估](docs/vscode-extensions.md)：全量 13 个容器内插件的作用说明、P0/P1/P2 必要性分级与精简建议。
- [架构设计与环境边界](docs/architecture.md)：四层职责划分、双架构构建、零侵入垫片机制与内网离线适配。
- [VSCode 插件体系与实战技巧](docs/plugins-and-tips.md)：`clangd` 选型、大仓排除配置、GDB 调试、AI 合规建议与配置同步。
- [常用快捷键速查](docs/shortcuts.md)：macOS 与 Linux / Windows 键位对照及 CLion 迁移建议。
- [高频问题排查 FAQ](docs/faq.md)：`clangd` 报错、GDB `ptrace`、SSH Agent 转发、GHCR 登录与离线构建排查。
