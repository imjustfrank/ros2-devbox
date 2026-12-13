# 架构设计与环境边界

本文说明 `ros2-devbox` 的四层职责划分、多架构镜像策略、零侵入垫片（shim）机制以及内网/离线环境适配方案。

## 1. 核心理念：Local UI + Dev Containers

机器人中台与 C++ 核心库通常面临三大痛点：代码仓体积大、编译工具链强绑定特定 Ubuntu / ROS 2 版本、本地宿主机环境极易被污染且难以在 macOS 与 Linux 之间对齐。

`ros2-devbox` 采用 **Local UI + Dev Containers** 架构：

- **本地零污染**：宿主机只装 VSCode（纯 UI 壳子）与 Docker（macOS 推荐 OrbStack），不在容器内安装桌面版 VSCode，也不使用卡顿的 VNC / X11 远程桌面。
- **容器内闭环**：编译器、ROS 2 环境、GDB、`clangd`、静态分析工具及语言服务插件全部运行在容器内，由 VSCode 自动注入轻量 `vscode-server` 衔接宿主机界面。
- **镜像纯工具化**：`rosbox:humble` 仅打包通用工具链与依赖，**严禁 `COPY` 业务代码**，从而实现“一套镜像服务所有 C++ / ROS 2 仓库”。

## 2. 四层职责与环境边界

明确“什么装在本机、什么打进基础镜像、什么放在工具镜像、什么由配置自动安装”，团队新人按表即可完成核对：

| 归属层级 | 负责安装的内容 | 说明与维护方式 |
| :--- | :--- | :--- |
| **Layer 1：宿主机（Host）**<br>基础软件与桥梁插件 | • **基础软件**：VSCode 本体、Docker（macOS 推荐 OrbStack）、Git（管理 SSH Key 与拉仓）<br>• **宿主机 VSCode 仅需 3 个桥梁插件**：<br>&nbsp;&nbsp;1. `Dev Containers` (`ms-vscode-remote.remote-containers`)<br>&nbsp;&nbsp;2. `Remote - SSH` (`ms-vscode-remote.remote-ssh`)<br>&nbsp;&nbsp;3. `Docker` (`ms-azuretools.vscode-docker`) | **严禁**在宿主机手动安装 ROS 2 或折腾多版本 C++ 编译器；个人主题、字体与键位等纯 UI 偏好插件留在宿主机并通过 Settings Sync 同步 |
| **Layer 2：`Dockerfile.base`**<br>通用基础镜像底座<br>`ghcr.io/imjustfrank/rosbox-base:humble` | • **系统与用户**：Ubuntu 22.04、非 root 的 `develop` 默认用户（避免宿主机挂载文件权限错乱）<br>• **编译与调试**：GCC 11 (`gcc`/`g++`)、CMake 3.28.3、Ninja、`colcon`、`ccache`、`clangd`、`clang-format`、`gdb`<br>• **机器人底座**：ROS 2 Humble 基础环境<br>• **运维排障 CLI**：`git`、`vim`、`tmux`、`ripgrep`、`tree`、`procps` (`ps`/`top`)、`htop`、`psmisc`、`lsof`、`strace`、`file`、`iproute2`、`ping`、`dnsutils`、`nc`、`wget`、`rsync`、`zip`/`unzip`、`jq` | 稳定底座，低频变更；团队统一维护并通过 CI 自动发布至 GHCR，保障基础层缓存命中率 |
| **Layer 3：`Dockerfile.develop`**<br>纯工具研发与质检层<br>`ghcr.io/imjustfrank/rosbox:humble` | • **代码静态检查与文档**：`clang-tidy`、`include-what-you-use` (`iwyu`)、`libclang-common-13-dev`、`doxygen`<br>• **测试与基准依赖**：`libgtest-dev`（GoogleTest）、`libbenchmark-dev`（Google Benchmark）<br>• **提交规范门禁**：`pre-commit`、`gitlint`<br>• **通用工作区骨架**：仅预置 `/workspace/Makefile`（封装 `colcon`）与空 `/workspace/src`，**绝不 `COPY` 任何源码** | 继承 `rosbox-base:humble` 构建；开箱满足 [`ros2-cpp-template`](https://github.com/imjustfrank/ros2-cpp-template) 的 `make check` / `asan` / `tsan` / `pre-commit` 全部质检门禁 |
| **Layer 4：`devcontainer/` 与 `vscode/`**<br>容器内插件与编辑器配置 | • **插件清单（`devcontainer/devcontainer.template.json`）**：`clangd`、`C/C++`（仅用于 `cppdbg` 调试）、`CMake Tools`、`Makefile Tools`、`Python`、`ROS 2`（`Ranch-Hand-Robotics.rde-ros-2`）、`YAML`、`XML`、`GitLens`、`Git Graph`、`Error Lens`、`Todo Tree`<br>• **编辑器配置（`vscode/`）**：`settings.json`（`clangd`、格式化、大仓排除）、`tasks.json`（一键编译/测试/清理）、`launch.json`（GDB Launch/Attach）<br>• **可选插件（不默认强装）**：`URDF` 及合规 AI 辅助插件由个人按需安装 | 随 `ros2-devbox` 集中维护；进入容器时由 VSCode 自动安装插件，并通过垫片目录将 `vscode/` 挂载到 `/workspace/.vscode`，**修改编辑器配置无需重打镜像** |

## 3. 多架构（`amd64` + `arm64`）原生镜像设计

同一套 `docker/Dockerfile.base` 与 `docker/Dockerfile.develop` 通过 GitHub Actions + `docker buildx` 同步构建 `linux/amd64` 与 `linux/arm64` 两个架构，并以统一的 Multi-arch Manifest List 发布至 GHCR：

```mermaid
flowchart TD
    SRC["docker/Dockerfile.base + Dockerfile.develop"] --> BX["Docker Buildx (GitHub Actions)"]
    BX --> AMD["linux/amd64 镜像层"]
    BX --> ARM["linux/arm64 镜像层"]
    AMD --> MAN["GHCR Multi-arch Manifest (rosbox-base:humble & rosbox:humble)"]
    ARM --> MAN
    MAN -->|Linux / Intel 宿主机| X86["拉取原生 amd64 镜像"]
    MAN -->|Apple Silicon Mac| MCHIP["拉取原生 arm64 镜像"]
```

核心收益：

1. **避免 QEMU 模拟性能断崖**：Apple Silicon（M1/M2/M3/M4）直接运行原生 ARM64 编译器与 `clangd`，编译速度与索引响应接近本机。
2. **统一镜像名无感切换**：无论团队成员使用 Mac 还是 Linux 工作站，均使用完全相同的 `ghcr.io/imjustfrank/rosbox:humble`，无需维护两套配置。
3. **macOS 磁盘 I/O 建议**：大仓挂载编译时，推荐在 macOS 上使用 OrbStack 替代传统 Docker Desktop；若单仓文件量极大，也可将构建目录（`build/`）放进 Docker Named Volume 进一步提升 I/O 性能。

## 4. 零侵入垫片（Shim）机制

传统 DevContainer 方案要求在每个业务代码仓中维护一份 `.devcontainer/devcontainer.json`，这在多仓协作中会带来两个问题：

- **侵入业务仓**：非容器开发成员或外部上游开源仓不希望仓库内混入个人/团队的 DevContainer 配置。
- **配置漂移**：工具链升级或插件清单调整时，需要逐个仓库提交 PR 同步修改。

`rosbox` 通过**受管垫片（Shim）机制**解耦“开发环境定义”与“业务代码仓库”：

1. **不写入业务仓库**：执行 `rosbox open /path/to/repo` 时，`rosbox` 不会在目标仓库创建 `.devcontainer/`，也不会把 `build/`、`install/`、`log/` 落到宿主机项目目录。
2. **统一映射至 `/workspace/src/<目录名>`**：`rosbox` 在本地受管目录中基于 `devcontainer/devcontainer.template.json` 为目标路径生成专属垫片配置，并将 `vscode/` 拷贝至该项目独立的垫片 `.vscode/` 目录后挂载到 `/workspace/.vscode`，自动注入：
   - 目标代码目录绑定挂载至 `/workspace/src/<目录名>`，VSCode 打开 `/workspace` 即可直接使用镜像内置的通用 `Makefile`（`make` / `make test` / `make clean`）；
   - `vscode/settings.json` 自动配置 `clangd` 指向 `/workspace/build`、开启保存格式化并排除 `build/`、`install/`、`log/`；`tasks.json` 与 `launch.json` 提供一键编译与 GDB 调试，且允许每个项目独立微调而不改脏 `ros2-devbox` 仓库；
   - `remoteUser: "develop"` 非 root 身份；
   - GDB 调试必需的 `--cap-add=SYS_PTRACE` 与 `--security-opt seccomp=unconfined`；
   - 宿主机 SSH Agent Forwarding 与 Git 基础配置透传。

## 5. 内网与离线环境适配

面向无法访问公网 GHCR 或有严格数据保密要求的研发内网，`ros2-devbox` 支持平滑切换至离线模式：

1. **离线本地构建镜像**：
   - 在具备基础 apt 镜像源的内网机器上，直接运行 `rosbox build --all` 按 `Dockerfile.base` -> `Dockerfile.develop` 顺序本地构建 `rosbox-base:humble` 与 `rosbox:humble`（日常仅改研发层时运行 `rosbox build` 即可复用底座缓存）。
2. **同步至私有镜像仓库（Harbor / 内网 Registry）**：
   - 在跳板机或 CI 节点拉取（或本地构建）双架构镜像后，重新 `docker tag` 并推送到内网仓库（如 `registry.internal.example.com/robotics/rosbox:humble`），然后在宿主机 shell 配置环境变量 `ROSBOX_IMAGE`（及按需 `ROSBOX_BASE_IMAGE`）指向私有地址即可供全团队高速拉取：
     ```bash
     export ROSBOX_IMAGE="registry.internal.example.com/robotics/rosbox:humble"
     export ROSBOX_BASE_IMAGE="registry.internal.example.com/robotics/rosbox-base:humble"
     ```
3. **纯离线代码构建闭环**：
   - 配合 [`ros2-cpp-template`](https://github.com/imjustfrank/ros2-cpp-template) 的“100% 本地离线红线”，容器内已预装 GoogleTest、Google Benchmark、Doxygen、IWYU、`clang-tidy` 等全部开发期依赖，业务构建过程无需联网下载 `FetchContent` 或外部包。
4. **内网 VSCode 插件分发**：
   - 若内网容器无法访问官方 VSCode Marketplace，可提前下载关键插件的 `.vsix` 离线包（特别是 `clangd`、`CMake Tools`），或配置内网扩展市场代理。

---

返回 [README.md](../README.md) · 下一篇：[VSCode 插件体系与实战技巧](plugins-and-tips.md)
