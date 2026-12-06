# 常用快捷键速查（macOS / Linux-Windows 对照）

面向 C++ / ROS 2 日常编码、大仓跳转与 GDB 调试的高频 VSCode 快捷键速查表。

## 1. 全局面板与窗口管理

| 功能 | macOS | Linux / Windows |
| :--- | :--- | :--- |
| 打开命令面板 | `Cmd + Shift + P` / `F1` | `Ctrl + Shift + P` / `F1` |
| 快速打开文件 | `Cmd + P` | `Ctrl + P` |
| 切换集成终端 | ``Ctrl + ` `` | ``Ctrl + ` `` |
| 新建集成终端 | ``Ctrl + Shift + ` `` | ``Ctrl + Shift + ` `` |
| 显示 / 隐藏侧边栏 | `Cmd + B` | `Ctrl + B` |
| 编辑器向右分屏 | `Cmd + \` | `Ctrl + \` |
| 切换分屏焦点 | `Cmd + 1 / 2 / 3` | `Ctrl + 1 / 2 / 3` |

## 2. 代码阅读与快速导航

| 功能 | macOS | Linux / Windows |
| :--- | :--- | :--- |
| 跳转到定义 | `F12` / `Cmd + 单击` | `F12` / `Ctrl + 单击` |
| 窥视定义（浮窗） | `Option + F12` | `Alt + F12` |
| 查找所有引用 | `Shift + F12` | `Shift + F12` |
| 头文件 / 源文件切换（`clangd`） | `Option + O` | `Alt + O` |
| 光标历史后退 / 前进 | `Ctrl + -` / `Ctrl + Shift + -` | `Alt + Left` / `Alt + Right` |
| 当前文件符号搜索（Outline） | `Cmd + Shift + O` | `Ctrl + Shift + O` |
| 全局工作区符号搜索 | `Cmd + T` | `Ctrl + T` |
| 跳转到指定行 | `Ctrl + G` | `Ctrl + G` |

## 3. 高效编辑与多光标批处理

| 功能 | macOS | Linux / Windows |
| :--- | :--- | :--- |
| 上下移动当前行 | `Option + Up / Down` | `Alt + Up / Down` |
| 向上 / 下复制当前行 | `Shift + Option + Up / Down` | `Shift + Alt + Up / Down` |
| 删除当前行 | `Cmd + Shift + K` | `Ctrl + Shift + K` |
| 选中下一个相同词（多光标） | `Cmd + D` | `Ctrl + D` |
| 选中所有相同词 | `Cmd + Shift + L` | `Ctrl + Shift + L` |
| 列选择（框选） | `Shift + Option + 鼠标拖动` | `Shift + Alt + 鼠标拖动` |
| 折叠 / 展开当前代码块 | `Option + Cmd + [` / `]` | `Ctrl + Shift + [` / `]` |
| 行注释 / 块注释 | `Cmd + /` / `Shift + Option + A` | `Ctrl + /` / `Shift + Alt + A` |

## 4. 查找、替换与重构

| 功能 | macOS | Linux / Windows |
| :--- | :--- | :--- |
| 当前文件查找 / 替换 | `Cmd + F` / `Option + Cmd + F` | `Ctrl + F` / `Ctrl + H` |
| 全局跨文件查找 / 替换 | `Cmd + Shift + F` / `Cmd + Shift + H` | `Ctrl + Shift + F` / `Ctrl + Shift + H` |
| 查找面板切换大小写 / 全字 / 正则 | `Option + C` / `W` / `R` | `Alt + C` / `W` / `R` |
| 全局重命名符号 | `F2` | `F2` |
| 快速修复（Quick Fix） | `Cmd + .` | `Ctrl + .` |
| 格式化文档 | `Shift + Option + F` | `Shift + Alt + F` |

## 5. GDB 调试控制

| 功能 | macOS | Linux / Windows |
| :--- | :--- | :--- |
| 启动调试 / 继续运行 | `F5` | `F5` |
| 单步跳过（Step Over） | `F10` | `F10` |
| 单步步入（Step Into） | `F11` | `F11` |
| 单步跳出（Step Out） | `Shift + F11` | `Shift + F11` |
| 切换断点 | `F9` | `F9` |
| 停止调试 | `Shift + F5` | `Shift + F5` |

## 6. 跨平台键位习惯建议

- **macOS 与 Linux 远程一致性**：macOS 上 `Cmd` 对应 Linux / Windows 的 `Ctrl`，但集成终端内 `Ctrl + C` 依然保留进程中断语义。建议保留默认映射，仅对个人高频冲突键（如切换终端、头文件/源文件切换）通过 `Settings Sync` 统一。
- **从 CLion 迁移**：习惯 CLion 的开发者无需安装完整 JetBrains 键位插件（容易与 VSCode 原生命令冲突），只需微调 **Navigate Back / Forward** 与 **Switch Header/Source**（命令 ID：`clangd.switchheadersource`）即可覆盖 90% 的日常高频导航。

---

返回 [README.md](../README.md) · 上一篇：[VSCode 插件体系与实战技巧](plugins-and-tips.md) · 下一篇：[高频问题排查 FAQ](faq.md)
