# ros2-devbox 设计文档

## 1. 设计目的

`ros2-devbox` 是一个面向 **ROS 2（Humble）+ C++** 的轻量级开发环境部署与启动工具，解决三个核心痛点：

- **免部署开发环境**：编译器、ROS 2、静态检查与调试工具全部固化在 Docker 镜像中，宿主机只需安装 VSCode 和 Docker（macOS 推荐 OrbStack），不再折腾本地环境。
- **开箱即用的 VSCode 体验**：通过 `rosbox open <目录>` 一键拉起 Dev Container，打开即自带插件清单、`clangd` 代码跳转、`Ctrl+Shift+B` 一键编译与 `F5` GDB 调试。
- **零侵入业务仓库**：不需要在每个业务代码仓提交 `.devcontainer/` 或 `.vscode/`，也不在宿主机项目目录生成 `build/`、`install/`、`log/` 构建产物。

---

## 2. 目录结构

```text
ros2-devbox/
├── Makefile                         # 宿主机统一入口（make install / image / open / test / doctor）
├── README.md                        # 项目首页与快速上手
├── .gitignore
├── .dockerignore                    # 白名单模式，仅放行镜像构建所需文件
│
├── bin/
│   └── rosbox                       # 核心 CLI（open / update / build / ls / clean / doctor / uninstall）
│
├── docker/                          # 镜像构建定义与容器内骨架
│   ├── Dockerfile.base              # 基础层：Ubuntu 22.04 + ROS 2 Humble + GCC/CMake/Ninja + 排障工具
│   ├── Dockerfile.develop           # 研发层：clang-tidy / iwyu / gtest / pre-commit + 工作区骨架
│   └── workspace.mk                 # 容器内通用 Makefile（COPY 进镜像成为 /workspace/Makefile）
│
├── devcontainer/                    # 容器启动配置与插件清单
│   └── devcontainer.template.json   # 挂载规则、GDB 权限、环境变量、容器内自动安装的插件列表
│
├── vscode/                          # VSCode 编辑器配置模板（挂载到容器 /workspace/.vscode）
│   ├── settings.json                # clangd 跳转、保存格式化、目录屏蔽、ROS/Python 路径
│   ├── tasks.json                   # Ctrl+Shift+B 一键编译 / 测试 / 清理任务
│   └── launch.json                  # F5 GDB 启动调试 / Attach 调试
│
├── scripts/                         # 宿主机侧脚本集中管理（被根目录 Makefile / CLI 调用）
│   ├── install.sh                   # 一键部署 rosbox CLI 与宿主机桥梁插件
│   ├── build_image.sh               # 本地构建 base / develop 镜像
│   ├── install_host_extensions.sh   # 宿主机安装 VSCode 桥梁插件（Dev Containers / Remote-SSH / Docker）
│   └── test.sh                      # 本地全链路自测
│
├── src/                             # 内置验证用 ROS 2 示例源码
│   └── example_cpp/                 # talker / listener 验证包
│
├── docs/                            # 项目设计、架构边界、插件实践、快捷键与 FAQ 文档
└── .github/workflows/build-images.yml
```

### 各目录与核心配置说明

| 目录 / 文件 | 职责 |
| :--- | :--- |
| `Makefile` | 宿主机统一入口，屏蔽底层脚本路径；后续调整脚本实现时，外部使用方式不变。 |
| `bin/` | 存放 `rosbox` 主 CLI，负责生成零侵入垫片（shim）、管理镜像与容器生命周期。 |
| `docker/` | 存放所有镜像构建输入：`Dockerfile.base`（稳定底座）、`Dockerfile.develop`（质检研发层）以及随镜像打包的容器内工作区 `workspace.mk`。 |
| `devcontainer/` | 只管“容器如何启动 + 自动安装哪些插件”，不包含编辑器具体行为配置。 |
| `vscode/` | 只管“VSCode 编辑器怎么用”：<br>• `settings.json`：禁用微软 C/C++ IntelliSense，统一用 `clangd` 读取 `/workspace/build/compile_commands.json` 跳转与格式化，屏蔽 `build/install/log`；<br>• `tasks.json`：将 `Ctrl+Shift+B` 绑定到容器内 `make build` / `make test` / `make clean`；<br>• `launch.json`：提供 `F5` GDB Launch 与 Attach 调试模板。 |
| `scripts/` | 统一收拢所有宿主机侧运维脚本（安装、镜像构建、宿主机插件、自测），清一色 `.sh`，不在宿主机以外运行。 |
| `src/` | 内置 `example_cpp` 验证包，方便快速校验编译、节点通信与 `F12` 代码跳转，不存放业务代码。 |
| `docs/` | 存放本项目设计文档、架构边界、插件技巧、快捷键速查与排障 FAQ。 |

---

## 3. 设计原因

1. **按运行环境与职责一刀切，方便阅读与协作**
   - `docker/` 放镜像构建输入（含强绑定的 `workspace.mk`），`scripts/` 只放宿主机 `.sh` 脚本，`devcontainer/` 管容器与插件，`vscode/` 管编辑器行为，`bin/` 管 CLI。每个目录只做一件事，新人看目录树就能定位文件。
2. **`scripts/` 集中脚本 + 根目录 `Makefile` 统一入口**
   - 宿主机脚本全部收拢在 `scripts/`，外部统一通过 `Makefile` 调用；后续优化脚本实现时，只要入口命令不变，用户和文档都无需改动。
3. **`vscode/` 与 `devcontainer/` 拆分，并通过垫片按项目拷贝挂载**
   - **不打进镜像**：改 `settings.json` / `tasks.json` / `launch.json` 即刻生效，无需重打 Docker 镜像。
   - **不直接读写挂载仓库内的 `vscode/`**：避免容器内插件或用户微调配置改脏 `~/.local/share/ros2-devbox` 的 Git 工作区，保证 `rosbox update`（`git pull --ff-only`）始终成功。
   - **按项目拷贝到 shim 再挂载**：`rosbox open` 会将 `vscode/*` 拷贝到 `~/.local/state/rosbox/projects/<slug>/.vscode/`（已存在则保留用户修改）再挂载到 `/workspace/.vscode`，每个项目可独立微调 `launch.json` 的调试目标，同时保持业务仓零污染，`rosbox clean` 可统一清理。
   - **共享插件缓存卷加速启动**：通过命名卷 `rosbox-vscode-extensions` 持久化挂载 `/home/develop/.vscode-server/extensions`，全机所有项目只需首次下载安装一次容器内插件，后续新建项目或重建容器均可秒开复用。
4. **`workspace.mk` 归属 `docker/` + 根目录白名单 `.dockerignore`**
   - `workspace.mk` 仅在容器内运行，与 `Dockerfile.develop` 强绑定，放在 `docker/` 后 CI 的 `docker/**` 路径监听天然覆盖，不会漏触发构建。
   - 根目录 `.dockerignore` 采用白名单模式（先 `*` 忽略全部，再仅放行 `docker/`），修改 `README.md`、`bin/rosbox`、`vscode/`、`scripts/` 或 `src/` 均不会导致镜像构建缓存失效，镜像保持 100% 纯工具化（容器内 `/workspace/src` 初始为空，业务或示例源码完全通过挂载进入）。
5. **去掉多余的 `c_cpp_properties.json`**
   - `settings.json` 已禁用微软 C/C++ IntelliSense 并完全交由 `clangd` 处理，`c_cpp_properties.json` 既不生效又容易硬编码架构（`gcc-arm64` / `gcc-x64`），直接省略更干净。

---

## 4. 简单使用方式

### 4.1 安装入口（二选一）

确保宿主机已安装 **VSCode** 与 **Docker**（macOS 推荐 OrbStack）：

- **方式 A：远程一键安装（推荐，无需先 clone）**
  ```bash
  curl -fsSL https://raw.githubusercontent.com/imjustfrank/ros2-devbox/main/scripts/install.sh | bash
  ```
- **方式 B：已克隆本仓库，通过根目录统一入口安装**
  ```bash
  make install
  ```

安装完成后检查环境就绪状态：

```bash
rosbox doctor
```

### 4.2 `rosbox` 常用命令

```bash
# 1. 打开任意 ROS 2 / C++ 项目目录（不传路径时默认打开内置示例 src/example_cpp）
rosbox open /path/to/your-project

# 2. 同步最新配置并拉取最新镜像
rosbox update

# 3. 体检宿主机 Docker / VSCode / 插件 / 镜像状态
rosbox doctor

# 4. 查看当前受管容器与镜像
rosbox ls

# 5. 清理已停止的受管容器与历史垫片（--all 含悬空镜像）
rosbox clean

# 6. 本地构建镜像（离线或修改 Dockerfile 后使用）
rosbox build          # 增量构建 develop（底座缺失时自动构建 base）
rosbox build --all    # 全量构建 base + develop

# 7. 卸载 rosbox 与受管目录（不影响业务代码）
rosbox uninstall
```

### 4.3 进入 VSCode 容器后

`rosbox open` 会将你的项目挂载到容器 `/workspace/src/<目录名>`，并自动加载 `/workspace/.vscode/` 配置与 `/workspace/Makefile`：

- **编译 / 测试 / 清理**：按 `Ctrl+Shift+B`（macOS `Cmd+Shift+B`），或在容器集成终端执行：
  ```bash
  make        # 等价于 make build（colcon + Ninja + ccache + compile_commands.json）
  make test   # 运行 colcon test
  make clean  # 清理容器内 build / install / log（不污染宿主机 Git 仓）
  ```
- **代码跳转与调试**：打开任意 `.cpp` 按 `F12` 即可通过 `clangd` 跳转定义；按 `F5` 可直接启动 GDB 调试或 Attach 到运行中的 ROS 2 节点。

---

返回 [README.md](../README.md) · 下一篇：[架构设计与环境边界](architecture.md)
