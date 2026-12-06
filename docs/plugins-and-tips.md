# VSCode 插件体系与实战技巧

本文沉淀了 ROS 2 + Modern C++ 大仓在 DevContainer 环境下的精选插件清单、性能排除配置、GDB 调试、可视化预留方案以及多端配置同步实践。

## 1. 精选插件体系（按核心场景分类）

> **安装位置原则**：只有 `Dev Containers`、`Remote - SSH`、`Docker` 三个“桥梁”插件安装在宿主机；其余语言、构建与项目协作插件全部由 `ros2-devbox` 的 `devcontainer.template.json` 在容器侧自动安装，避免宿主机冗余污染。

### 1.1 C++ 语言服务、构建与代码规范

- **语言服务与补全底座：`clangd`（主力）vs Microsoft `C/C++`**
  - 强烈推荐以 **`clangd`** (`llvm-vs-code-extensions.vscode-clangd`) 作为唯一 C++ 语义索引与补全引擎。它直接消费编译数据库 `compile_commands.json`，在 C++17/20 复杂模板推导、跨模块大仓跳转与内存占用上显著优于默认 IntelliSense。
  - 若为了复用 **`cppdbg`** 图形化 GDB 调试适配器而同时安装了 Microsoft `C/C++` (`ms-vscode.cpptools`)，**必须**关闭其 IntelliSense 避免双引擎抢占 CPU 与报错冲突（`ros2-devbox` 的 `config/devcontainer.template.json` 已默认注入该配置）：

    ```json
    {
      "C_Cpp.intelliSenseEngine": "disabled"
    }
    ```

- **工程构建与任务管理**：
  - `CMake Tools` (`ms-vscode.cmake-tools`)：支持多构建预设切换、目标选择与一键 Debug，体验接近 CLion。
  - `Makefile Tools` (`ms-vscode.makefile-tools`)：适配以根目录 `Makefile` 为统一入口的仓库（如 `ros2-cpp-template`）。
  - 单文件算法片段验证可按需配合 `tasks.json` 或 `Code Runner`。
- **代码风格与静态检查**：配合仓库根目录的 `.clang-format`（开启保存自动格式化）与 `.clangd` 配置，统一中台风格，减少 Code Review 噪音。

### 1.2 机器人与配置文件生态

- `ROS 2` (`Ranch-Hand-Robotics.rde-ros-2`)：支持 ROS 2 节点状态、Launch 文件辅助与消息定义浏览（替代已停止维护的旧版 `ms-iot.vscode-ros`）。
- `URDF`（按需）：机器人模型描述文件高亮与校验。
- `YAML` (`redhat.vscode-yaml`) 与 `XML` (`redhat.vscode-xml`)：用于编写与校验 `package.xml`、参数配置与 Launch 文件。

### 1.3 Docker、远程开发与 CI

- **宿主机三件套（仅装本机）**：
  - `Dev Containers`：无缝连接 `rosbox` 拉起的容器环境。
  - `Remote - SSH`：连接远端 Linux 开发机或机器人实机调试。
  - `Docker`：查看镜像、容器状态、日志及检查 Dockerfile 语法。
- **CI / 流水线辅助（按需）**：`GitHub Actions` / `GitLab Workflow`，在编辑器内直接校验流水线 YAML 与查看构建状态。

### 1.4 AI 辅助开发（合规红线与工具选型）

> **默认不强装**：出于团队合规与账号授权边界考虑，`config/devcontainer.template.json` 默认不强制安装任何 AI 插件；以下工具请结合团队规范按需个人安装。

- **精准补全的前提**：AI 对 C++ 模板、头文件依赖与跨文件调用的理解，高度依赖 `clangd` + `compile_commands.json` 提供的准确符号上下文；请先确保工程可正常编译并生成编译数据库。
- **代码保密红线**：
  - 严格遵守团队允许使用的 AI 工具边界（企业商业授权 vs 内网私有模型），**严禁将未脱敏的核心中台源码上传至未经授权的公网服务**。
- **上下文打包工具**：
  - `4copy`（及同类如 `Copy4AI`）：一键将选定目录结构与多文件源码打包到剪贴板，适合向内网大模型或网页对话快速投喂完整上下文。
- **行内补全与对话插件**：
  - `GitHub Copilot`：生态成熟，C++ 样板代码、单元测试与多文件重构表现稳定（需企业合规授权）。
  - `Continue` / `Cline`（开源 + BYOM）：支持对接本地模型（如 Ollama + DeepSeek / Qwen）或公司私有 API，适合离线与高保密内网环境。
  - `Windsurf`（原 Codeium）：轻量、响应快，适合 C++ / Python / Shell 混合日常开发（按合规要求选用）。

### 1.5 Git 协作与代码阅读提效

- `GitLens` (`eamodio.gitlens`)：行级 Blame 溯源、提交历史追踪，适合中台多人协作排查回归问题。
- `Git Graph` (`mhutchie.git-graph`)：分支拓扑可视化，直观执行 Cherry-pick 与冲突比对。
- `Error Lens` (`usernamehw.errorlens`)：在代码行尾实时高亮编译错误与 `clang-tidy` / `clangd` 告警，免去频繁鼠标悬停。
- `Todo Tree` (`gruntfuggly.todo-tree`) / `Bookmarks`：在长链路源码阅读与重构过程中快速标记关键节点。

## 2. 大仓性能优化：`.vscode/settings.json` 排除配置

C++ / ROS 2 工作区编译后会在 `build/`、`install/`、`log/` 中产生数万个中间文件与符号链接。在项目级 `.vscode/settings.json` 中屏蔽产物目录，可显著降低文件监听开销并避免全局搜索命中生成物：

```json
{
  "files.exclude": {
    "**/build": true,
    "**/install": true,
    "**/log": true
  },
  "search.exclude": {
    "**/build": true,
    "**/install": true,
    "**/log": true,
    "**/third_party": true
  },
  "files.watcherExclude": {
    "**/build/**": true,
    "**/install/**": true,
    "**/log/**": true
  }
}
```

## 3. 构建任务与 GDB 调试实战

`rosbox` 在启动容器时已自动注入 `--cap-add=SYS_PTRACE` 与 `--security-opt seccomp=unconfined`，容器内可直接使用 GDB 断点调试或 Attach 运行中进程。

### 3.1 `tasks.json`：一键触发编译

在业务仓库的 `.vscode/tasks.json` 中配置标准构建命令（以 `colcon` 或 `make` 为例）：

```json
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "build: debug",
      "type": "shell",
      "command": "colcon build --cmake-args -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
      "group": {
        "kind": "build",
        "isDefault": true
      },
      "problemMatcher": ["$gcc"]
    }
  ]
}
```

若使用 `ros2-cpp-template` 的根目录 `Makefile`，直接将 `command` 设为 `make build` 即可（默认开启 Ninja、`ccache` 与 `CMAKE_EXPORT_COMPILE_COMMANDS=ON`）。

### 3.2 `launch.json`：启动或 Attach 调试

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "GDB: Launch Target",
      "type": "cppdbg",
      "request": "launch",
      "program": "${workspaceFolder}/build/your_target_binary",
      "args": [],
      "cwd": "${workspaceFolder}",
      "MIMode": "gdb",
      "setupCommands": [
        {
          "description": "Enable pretty-printing for gdb",
          "text": "-enable-pretty-printing",
          "ignoreFailures": true
        }
      ]
    },
    {
      "name": "GDB: Attach to Process",
      "type": "cppdbg",
      "request": "attach",
      "program": "${workspaceFolder}/build/your_target_binary",
      "processId": "${command:pickProcess}",
      "MIMode": "gdb"
    }
  ]
}
```

## 4. 中台调试与 Foxglove 可视化说明

- **日常主力（轻量终端 / SSH）**：日常中台开发建议直接在容器集成终端或 `rosbox shell` 中查看日志、运行 `ctest` 与 `ros2 topic echo`，保持容器无 GUI 依赖、启动飞快。
- **可视化按需扩展（Foxglove）**：不在容器内强行折腾 X11 转发跑 RViz（重度 3D 点云建议交由专用图形机）。若需在本地可视化 Topic / 曲线 / 轨迹，可在容器内运行 `foxglove_bridge`，通过端口映射（默认 WebSocket 端口 `8765`）连接宿主机的 **Foxglove Studio**，并设置独立的 `ROS_DOMAIN_ID` 避免与局域网内其他机器人节点互相干扰。

## 5. 环境同步与个人配置管理

建议遵循“**公共配置进模板，个人偏好走云同步**”的分离原则：

1. **项目级工具与插件**：统一维护在 `ros2-devbox` 的 `devcontainer.template.json` 中，通过 `rosbox update` 同步给全体成员。
2. **个人 UI 偏好**：主题配色、字体、快捷键、代码片段等通过 VSCode 内置 **Settings Sync**（GitHub / Microsoft 账号）在多台设备间同步。
3. **离线导出宿主机插件清单**：如需在换机或离线环境迁移宿主机插件，可执行：

   ```bash
   # 导出当前本机已装插件列表
   code --list-extensions > extensions.txt

   # 在新机器批量恢复
   xargs -n 1 code --install-extension < extensions.txt
   ```

---

返回 [README.md](../README.md) · 上一篇：[架构设计与环境边界](architecture.md) · 下一篇：[常用快捷键速查](shortcuts.md)
