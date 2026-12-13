<p align="center">
  <img src="./assets/readme/hero.svg" width="100%" alt="ros2-devbox：一条命令打开任意 ROS 2 Humble 与 C++17/20 仓库的零侵入 DevContainer 开发盒子">
</p>

<p align="center">
  <a href="#三步上手">快速上手</a> ·
  <a href="#工作原理">工作原理</a> ·
  <a href="#rosbox-命令速查">命令速查</a> ·
  <a href="docs/design.md">设计文档</a> ·
  <a href="docs/vscode-extensions.md">插件评估</a> ·
  <a href="docs/faq.md">排障 FAQ</a>
</p>

**ros2-devbox** 是面向 **ROS 2（Humble）+ Modern C++（17/20）** 的零侵入 DevContainer 开发盒子，与 [`ros2-cpp-template`](https://github.com/imjustfrank/ros2-cpp-template) 配套使用。

宿主机只需要安装 VSCode 和 Docker（macOS 推荐 [OrbStack](https://orbstack.dev/)），无需折腾本地 ROS 2 与编译器，也无需向业务代码仓提交 `.devcontainer/` 或 `.vscode/`，即可在 **macOS（Apple Silicon）** 与 **Linux（x86_64）** 上一条命令进入开箱即用的研发与质检环境。

---

## 三步上手

### 1. 一键安装 `rosbox`

```bash
curl -fsSL https://raw.githubusercontent.com/imjustfrank/ros2-devbox/main/scripts/install.sh | bash
```

> 若已克隆本仓库，也可直接执行 `make install`。安装后运行 `rosbox doctor` 检查 Docker、VSCode 桥梁插件与镜像状态。

### 2. 打开项目（或先体验内置示例）

```bash
# 不传路径：默认打开内置验证包 ros2-devbox/src/example_cpp
rosbox open

# 打开任意本地 ROS 2 / C++ 单包或多包仓库
rosbox open /path/to/your-project
```

进入容器后，项目目录已挂载至 `/workspace/src/<目录名>`，按 `Ctrl+Shift+B`（macOS `Cmd+Shift+B`）或在集成终端运行：

```bash
make        # colcon build + Ninja + ccache，自动生成 build/compile_commands.json
make test   # 运行 colcon test 并输出汇总
make clean  # 清理容器内 build / install / log（不污染宿主机 Git 仓）
```

打开任意 `.cpp` 文件按 `F12` 即可通过 `clangd` 跳转定义，按 `F5` 直接启动 GDB 调试或 Attach 到运行中的 ROS 2 节点。

### 3. 同步最新配置与镜像

```bash
rosbox update
```

---

## 为什么用 ros2-devbox

- **宿主机零污染、业务仓零侵入**：`rosbox open` 在独立状态目录生成受管垫片（shim），按项目拷贝并挂载 `.vscode/`，构建产物全部留在容器内，绝不改脏你的业务 Git 工作区。
- **双架构原生镜像，告别模拟卡顿**：GitHub Actions 持续发布 `linux/amd64` + `linux/arm64` 双架构镜像至 GHCR，Apple Silicon 与 x86 Linux 均运行原生编译器与 `clangd`。
- **全机共享插件缓存卷**：容器内插件持久化在命名卷 `rosbox-vscode-extensions`，首次装完一次后，后续打开任意新项目或重建容器直接秒开复用。
- **开箱满足 `make check` 全量质检**：预置 ROS 2 Humble、GCC 11、CMake 3.28.3、Ninja、`ccache`、`clangd`、`clang-format`、`clang-tidy`、`iwyu`、`doxygen`、GoogleTest / Google Benchmark、`pre-commit` 与 `gitlint`。

---

## 工作原理

<p align="center">
  <img src="./assets/readme/architecture.svg" width="100%" alt="ros2-devbox 架构图：宿主机极简壳子、双层多架构镜像与插件缓存卷、容器内 /workspace 研发闭环">
</p>

两层预构建镜像职责分离：

- **`ghcr.io/imjustfrank/rosbox-base:humble`**：稳定运行与编译底座（Ubuntu 22.04 + GCC 11 + CMake 3.28.3 + ROS 2 Humble + `clangd` / `clang-format` / `gdb` / `ccache` + 常用运维排障工具）。
- **`ghcr.io/imjustfrank/rosbox:humble`**：纯工具研发与质检层（**不 `COPY` 任何源码**，追加 `clang-tidy`、`iwyu`、`doxygen`、`libgtest-dev`、`libbenchmark-dev`、`pre-commit`、`gitlint` 及 `/workspace/Makefile`）。

---

## `rosbox` 命令速查

| 命令 | 说明 |
| :--- | :--- |
| `rosbox open [dir]` | 将指定目录挂载至 `/workspace/src/<目录名>` 并以零侵入 DevContainer 打开（默认 `ros2-devbox/src/example_cpp`） |
| `rosbox update` | 更新本地 `ros2-devbox` 并拉取 GHCR 最新镜像 |
| `rosbox build [--all]` | 本地构建 `rosbox:humble`（底座缺失时自动构建 `rosbox-base:humble`；`--all` 强制全量构建） |
| `rosbox ls` | 查看受管容器与本地镜像状态 |
| `rosbox clean [--all] [--force]` | 清理已停止的受管容器与历史垫片（`--force` 含运行中容器，`--all` 额外清理悬空镜像层） |
| `rosbox doctor` | 一键体检宿主机 Docker、VSCode CLI、桥梁插件、SSH Agent 与镜像状态 |
| `rosbox uninstall` | 卸载 `rosbox` 命令及本地受管目录（不影响用户业务代码） |

---

## 仓库目录与文档导航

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
├── assets/readme/       # README 原生 SVG 视觉资产
├── .github/             # GitHub Actions 多架构镜像自动构建发布流水线
└── docs/                # 项目设计、插件评估、架构边界、快捷键与排障文档
```

| 文档 | 内容摘要 |
| :--- | :--- |
| [项目设计文档](docs/design.md) | 设计目的、目录结构与职责、解耦设计原因及快速使用方式 |
| [容器内 VSCode 插件清单与评估](docs/vscode-extensions.md) | 全量 13 个容器内插件的作用说明、P0/P1/P2 必要性分级与精简建议 |
| [架构设计与环境边界](docs/architecture.md) | 四层职责划分、双架构构建、零侵入垫片机制与内网离线适配 |
| [VSCode 插件体系与实战技巧](docs/plugins-and-tips.md) | `clangd` 选型、大仓排除配置、GDB 调试、AI 合规建议与配置同步 |
| [常用快捷键速查](docs/shortcuts.md) | macOS 与 Linux / Windows 键位对照及 CLion 迁移建议 |
| [高频问题排查 FAQ](docs/faq.md) | `clangd` 报错、GDB `ptrace`、SSH Agent 转发、GHCR 登录与离线构建排查 |
