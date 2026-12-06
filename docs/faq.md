# 高频问题排查 FAQ

本文整理了使用 `ros2-devbox` 与 `rosbox` 进行 ROS 2 / C++ 容器化开发时最常遇到的问题与对应解法。

---

## Q1：`clangd` 满屏红波浪线或按 `F12` 无法跳转到定义

**常见原因**：
1. 尚未完成首次构建，或 CMake 未导出编译数据库 `compile_commands.json`。
2. 编译数据库位于子目录（例如 `build/` 或 `build/debug/`），但 `clangd` 未正确指向该目录。
3. 同时启用了 Microsoft `C/C++` 插件的 IntelliSense，与 `clangd` 发生冲突。

**排查与修复**：
1. 确认构建时开启 `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON`：
   ```bash
   # ROS 2 colcon 工作区
   colcon build --cmake-args -DCMAKE_EXPORT_COMPILE_COMMANDS=ON

   # 或 ros2-cpp-template 仓库
   make build
   ```
2. 确认工作区根目录或 `build/` 下已生成非空的 `compile_commands.json`。若在子目录中，可在项目根目录创建 `.clangd` 指定路径（或建立软链接）：
   ```yaml
   # .clangd
   CompileFlags:
     CompilationDatabase: build
   ```
3. 如果安装了 Microsoft `C/C++` 插件（用于 `cppdbg` 调试），务必在设置中禁用其语法引擎：
   ```json
   "C_Cpp.intelliSenseEngine": "disabled"
   ```
4. 完成上述配置后，在 VSCode 命令面板执行 **`clangd: Restart language server`** 重新索引。

---

## Q2：容器内 GDB 无法 Attach 进程（报错 `ptrace: Operation not permitted`）

**原因**：Docker 默认安全策略禁用了 `ptrace` 系统调用，导致 GDB 无法挂载调试运行中的节点或进程。

**排查与修复**：
- 使用 `rosbox open` 或 `rosbox shell` 启动的容器**默认已自动注入**调试所需权限，通常开箱可用。
- 如果你是手动 `docker run` 或使用仓库自定义 `.devcontainer/devcontainer.json`，请确保显式添加以下参数后重建容器：
  ```json
  "runArgs": [
    "--cap-add=SYS_PTRACE",
    "--security-opt",
    "seccomp=unconfined"
  ]
  ```

---

## Q3：容器内无法 `git pull` 或拉取私有子模块（`Permission denied (publickey)`）

**原因**：容器内没有宿主机的 SSH 私钥文件，且宿主机的 SSH Agent 未加载密钥或未能转发进容器。

**排查与修复**：
1. 在**宿主机**终端检查 SSH Agent 是否已加载私钥：
   ```bash
   ssh-add -l
   ```
   若输出 `The agent has no identities`，先将私钥加入 Agent：
   ```bash
   # Linux
   ssh-add ~/.ssh/id_ed25519

   # macOS（同时写入钥匙串）
   ssh-add --apple-use-keychain ~/.ssh/id_ed25519
   ```
2. macOS 建议在 `~/.ssh/config` 中启用自动加载：
   ```sshconfig
   Host *
     AddKeysToAgent yes
     UseKeychain yes
   ```
3. 重新打开容器并在容器终端确认 `echo "$SSH_AUTH_SOCK"` 非空且 `ssh-add -l` 能列出宿主机密钥。Dev Containers 与 `rosbox` 会自动转发本地 Agent，**切勿将私钥直接拷贝进镜像或容器内**。

---

## Q4：拉取 GHCR 镜像提示 `unauthorized` / `denied`

**原因**：当镜像仓库设为私有（Private）或触发 GitHub Container Registry 匿名拉取限流时，未登录的 `docker pull` 会被拒绝。

> **维护者提示**：个人 GitHub 账号首次通过 GitHub Actions 向 GHCR 推送新包（`rosbox-base`、`rosbox`）时，Package 默认可见性为 **Private**（即便源码仓为 Public）。若希望团队成员免登录直接 `docker pull`，首次发布后请前往 GitHub 个人主页 -> **Packages** -> 对应镜像 -> **Package settings** -> **Change visibility** 设为 **Public**。

**排查与修复**：
1. 前往 GitHub 生成具备 **`read:packages`** 权限的 Personal Access Token（Classic PAT）。
2. 在宿主机登录 GHCR：
   ```bash
   echo "<YOUR_GITHUB_PAT>" | docker login ghcr.io -u <YOUR_GITHUB_USERNAME> --password-stdin
   ```
3. 登录成功后重新执行 `rosbox update` 或 `rosbox open`。

---

## Q5：命令异常或不确定缺了哪个前置依赖，如何一键排查？

直接运行内置体检命令：

```bash
rosbox doctor
```

`rosbox doctor` 会依次检测 Docker 守护进程状态、架构信息、VSCode CLI（`code`）、宿主机 3 个桥梁插件、本地镜像就绪情况及 SSH Agent 状态，并给出明确修复指引。

若需要排查残留容器或释放空间，可配合使用：

```bash
rosbox ls                 # 查看 rosbox 管理的容器与镜像
rosbox clean              # 清理已停止的容器与旧垫片（默认不杀运行中容器）
rosbox clean --force      # 强制连同运行中的受管容器一并清理
rosbox clean --all        # 额外清理悬空 Docker 镜像层
```

---

## Q6：内网 / 离线环境无法访问 GHCR，如何获取镜像？

无法拉取 `ghcr.io/imjustfrank/rosbox:humble` 时，可直接在本地从源码 Dockerfile 构建完整两层镜像：

```bash
rosbox build --all
```

该命令会按顺序重新构建：
1. `rosbox-base:humble`（基于 `docker/Dockerfile.base`）
2. `rosbox:humble`（基于 `docker/Dockerfile.develop`）

若本地已有底座镜像、仅修改研发工具层，直接运行 `rosbox build` 即可复用底座（底座缺失时也会自动先构建底座）。若团队部署了私有镜像仓库（如 Harbor），也可配置 `ROSBOX_IMAGE` / `ROSBOX_BASE_IMAGE` 指向内网 Registry，详见 [架构设计与环境边界 - 内网与离线环境适配](architecture.md#5-内网与离线环境适配)。

---

## Q7：macOS 上挂载大仓编译偏慢，或容器内新建文件权限异常

- **磁盘 I/O 提速**：macOS 强烈建议使用 [OrbStack](https://orbstack.dev/) 替代传统 Docker Desktop（默认 VirtioFS 且内存/IO 开销显著更低）。
- **文件权限对齐**：`rosbox-base:humble` 内置了非 root 的 `develop` 默认用户。若在 Linux 宿主机上宿主机 UID 与容器内 `develop` UID 不一致，避免使用 `root` 身份在挂载目录中生成构建产物；可先清理旧 `build/` 后在容器内以 `develop` 用户重新构建。

---

返回 [README.md](../README.md) · 上一篇：[常用快捷键速查](shortcuts.md)
