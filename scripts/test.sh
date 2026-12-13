#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ros2-devbox 本地全链路自测脚本（免推 GitHub Actions，一键在本地拉起容器实测）
# 100% 兼容 macOS 默认 Bash 3.2 与 Linux Bash 4/5。
#
# 用法：
#   ./scripts/test.sh [选项]
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROSBOX_BIN="${REPO_ROOT}/bin/rosbox"
DOCKERFILE_BASE="${REPO_ROOT}/docker/Dockerfile.base"

DEV_IMAGE="${ROSBOX_IMAGE:-ghcr.io/imjustfrank/rosbox:humble}"

DO_PULL=false
DO_BUILD=""
QUICK_MODE=false
EXTRA_PROJECT=""

usage() {
  cat <<EOF
用法: $(basename "$0") [选项]

在本地拉起容器对 ros2-devbox 镜像、脚本与 CLI 进行端到端验证（无需推送 GitHub Actions）。

选项:
      --pull             测试前先执行 docker pull 拉取远端最新镜像
      --build            测试前先在本地全量构建 base + develop 镜像（rosbox build --all）
      --build-dev        测试前先在本地增量构建 develop 镜像（rosbox build --develop）
      --quick            快速模式：仅运行 [1] 静态校验 + [2] 容器工具链冒烟测试
      --project <dir>    额外挂载指定 C++ / ROS 2 工程到 /workspace/src/<name> 验证构建与 check
  -h, --help             显示帮助信息

示例:
  ./scripts/test.sh                                      # 用当前本地镜像跑完整 4 步自测
  ./scripts/test.sh --pull                               # 拉取 GHCR 最新镜像并验证
  ./scripts/test.sh --build-dev                          # 改完 Dockerfile.develop 后本地构建并自测
  ./scripts/test.sh --quick                              # 仅做静态校验 + 容器内工具链冒烟测试
  ./scripts/test.sh --project /path/to/ros2-cpp-template # 额外用真实仓库联合验证
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pull)
      DO_PULL=true
      shift
      ;;
    --build)
      DO_BUILD="all"
      shift
      ;;
    --build-dev)
      DO_BUILD="develop"
      shift
      ;;
    --quick)
      QUICK_MODE=true
      shift
      ;;
    --project)
      if [[ $# -lt 2 ]]; then
        echo "[ERROR] --project 需要指定工程目录路径" >&2
        exit 1
      fi
      EXTRA_PROJECT="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[ERROR] 未知参数: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "${DO_PULL}" == "true" && -n "${DO_BUILD}" ]]; then
  echo "[ERROR] --pull 与 --build / --build-dev 互斥，请仅选其一。" >&2
  exit 1
fi

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/rosbox-test.XXXXXX")"
cleanup() {
  rm -rf "${TMP_ROOT}"
}
trap cleanup EXIT

parse_base_arg() {
  local key="$1"
  grep -E "^ARG[[:space:]]+${key}=" "${DOCKERFILE_BASE}" | head -n 1 | cut -d'=' -f2- | tr -d '[:space:]"'\'''
}

EXPECTED_GCC="$(parse_base_arg "GCC_VERSION")"
EXPECTED_GCC="${EXPECTED_GCC:-11}"

# 可选前置步骤：拉取或构建镜像
if [[ "${DO_PULL}" == "true" ]]; then
  echo ">>> [前置] 拉取远端镜像: ${DEV_IMAGE} ..."
  docker pull "${DEV_IMAGE}"
elif [[ "${DO_BUILD}" == "all" ]]; then
  echo ">>> [前置] 本地全量构建 base + develop 镜像..."
  "${ROSBOX_BIN}" build --all
elif [[ "${DO_BUILD}" == "develop" ]]; then
  echo ">>> [前置] 本地增量构建 develop 镜像..."
  "${ROSBOX_BIN}" build --develop
fi

# ------------------------------------------------------------------------------
# [1/4] 静态语法、Bash 3.2 兼容、JSON/YAML/XML 与文档内链校验
# ------------------------------------------------------------------------------
echo ">>> [1/4] 静态校验（Shell / Bash 3.2 兼容 / JSON / YAML / XML / Markdown 链接）..."

SCRIPTS=(
  "${REPO_ROOT}/bin/rosbox"
  "${REPO_ROOT}/scripts/install.sh"
  "${REPO_ROOT}/scripts/build_image.sh"
  "${REPO_ROOT}/scripts/install_host_extensions.sh"
  "${REPO_ROOT}/scripts/test.sh"
)
for script in "${SCRIPTS[@]}"; do
  bash -n "${script}"
done

# 校验所有脚本均不含 Bash 4+ 专属语法（保障 macOS 默认 /bin/bash 3.2 可直接执行）
python3 -c '
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
scripts = [
    root / "bin/rosbox",
    root / "scripts/install.sh",
    root / "scripts/build_image.sh",
    root / "scripts/install_host_extensions.sh",
    root / "scripts/test.sh",
]
bad_re = re.compile(
    r"\b(" + "map" + "file|" + "read" + "array)\b|"
    + "decl" + r"are\s+-[a-zA-Z]*A|\$\{[^}]*" + ",," + r"\}"
)
errors = []
for s in scripts:
    for idx, line in enumerate(s.read_text(encoding="utf-8").splitlines(), start=1):
        code = line.split("#", 1)[0]
        if bad_re.search(code):
            errors.append(f"{s.relative_to(root)}:{idx}: Bash 4+ syntax found: {line.strip()}")
if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
' "${REPO_ROOT}"

# 校验 JSON / YAML / XML 与内部 Markdown 相对链接
python3 -c '
import json, pathlib, re, sys
import xml.etree.ElementTree as ET

root = pathlib.Path(sys.argv[1])

tpl_text = (root / "devcontainer/devcontainer.template.json").read_text(encoding="utf-8")
json.loads(tpl_text)

# 校验 vscode/ 下所有 JSON 配置文件语法合法
for vf in sorted((root / "vscode").glob("*.json")):
    json.loads(vf.read_text(encoding="utf-8"))

# 验证 template 替换后（含带空格路径）为合法 JSON 且挂载到 /workspace/src/<name> 与 /workspace/.vscode
def jesc(s):
    return json.dumps(s)[1:-1]
rendered = tpl_text
for k, v in [
    ("{{PROJECT_NAME}}", jesc("demo project")),
    ("{{IMAGE}}", jesc("ghcr.io/imjustfrank/rosbox:humble")),
    ("{{HOST_PROJECT_DIR}}", jesc("/tmp/my demo project")),
    ("{{VSCODE_CONFIG_DIR}}", jesc("/tmp/shim/.vscode")),
]:
    rendered = rendered.replace(k, v)
parsed = json.loads(rendered)
assert parsed["workspaceFolder"] == "/workspace", parsed["workspaceFolder"]
assert "target=/workspace/src/demo project" in parsed["workspaceMount"], parsed["workspaceMount"]
assert any("target=/workspace/.vscode" in m for m in parsed.get("mounts", [])), parsed.get("mounts")
assert any("target=/home/develop/.vscode-server/extensions" in m for m in parsed.get("mounts", [])), parsed.get("mounts")

# 校验内置示例包 package.xml（若仍存在）
example_xml = root / "src/example_cpp/package.xml"
if example_xml.exists():
    ET.parse(example_xml)

# 若本机装有 PyYAML 则校验 GitHub Actions 工作流 YAML
try:
    import yaml
    yaml.safe_load((root / ".github/workflows/build-images.yml").read_text(encoding="utf-8"))
except ImportError:
    pass

# 校验 README.md 与 docs/*.md 内部相对链接存在
link_re = re.compile(r"\[[^\]]+\]\(([^)#]+)(?:#[^)]*)?\)")
md_files = [root / "README.md"] + sorted((root / "docs").glob("*.md"))
broken = []
for mf in md_files:
    for match in link_re.finditer(mf.read_text(encoding="utf-8")):
        target = match.group(1).strip()
        if target.startswith(("http://", "https://", "mailto:")):
            continue
        resolved = (mf.parent / target).resolve()
        if not resolved.exists():
            broken.append(f"{mf.relative_to(root)} -> {target}")
if broken:
    print("Broken markdown links:\n  " + "\n  ".join(broken), file=sys.stderr)
    sys.exit(1)
' "${REPO_ROOT}"
echo "  [OK] 静态校验全部通过。"

# ------------------------------------------------------------------------------
# [2/4] 容器拉起与核心工具链冒烟测试
# ------------------------------------------------------------------------------
echo ">>> [2/4] 容器工具链冒烟测试（镜像: ${DEV_IMAGE}）..."

if ! docker info >/dev/null 2>&1; then
  echo "[ERROR] Docker daemon 不可用，请先启动 Docker / OrbStack。" >&2
  exit 1
fi
if ! docker image inspect "${DEV_IMAGE}" >/dev/null 2>&1; then
  echo "[ERROR] 本地未找到镜像 '${DEV_IMAGE}'。" >&2
  echo "        请先执行 './scripts/test.sh --pull' 拉取远端镜像，或 './scripts/test.sh --build' 本地构建。" >&2
  exit 1
fi

docker run --rm "${DEV_IMAGE}" bash -c "
  set -eo pipefail

  # 1. 验证容器预置 /workspace/Makefile、空的 /workspace/src 以及可写的扩展缓存目录
  test -f /workspace/Makefile || { echo '[FAIL] 缺失 /workspace/Makefile' >&2; exit 1; }
  test -d /workspace/src || { echo '[FAIL] 缺失 /workspace/src' >&2; exit 1; }
  test -z \"\$(ls -A /workspace/src)\" || { echo '[FAIL] 镜像内 /workspace/src 应为空目录，实际包含: '\$(ls -A /workspace/src) >&2; exit 1; }
  test -d /home/develop/.vscode-server/extensions && test -w /home/develop/.vscode-server/extensions || { echo '[FAIL] /home/develop/.vscode-server/extensions 不可写' >&2; exit 1; }

  # 2. 验证非交互 shell 无需手动 source 即可找到 ros2、ccache 软链与 ldconfig
  command -v ros2 >/dev/null 2>&1 || { echo '[FAIL] 非交互 shell PATH 缺失 ros2' >&2; exit 1; }
  ros2 --help >/dev/null
  test -L /usr/lib/ccache/g++ || { echo '[FAIL] 缺失 /usr/lib/ccache/g++ 软链' >&2; exit 1; }
  test -L /usr/lib/ccache/c++ || { echo '[FAIL] 缺失 /usr/lib/ccache/c++ 软链' >&2; exit 1; }
  ldconfig -p | grep -q 'librclcpp.so' || { echo '[FAIL] ldconfig 未注册 librclcpp.so' >&2; exit 1; }

  # 3. 验证默认 g++/c++ 均指向预期 GCC 主版本
  gxx_ver=\$(g++ --version | head -n 1)
  cxx_ver=\$(c++ --version | head -n 1)
  echo \"  g++: \${gxx_ver}\"
  echo \"  c++: \${cxx_ver}\"
  echo \"\${gxx_ver}\" | grep -q \" ${EXPECTED_GCC}\\.\" || { echo '[FAIL] g++ 主版本非 GCC ${EXPECTED_GCC}' >&2; exit 1; }
  echo \"\${cxx_ver}\" | grep -q \" ${EXPECTED_GCC}\\.\" || { echo '[FAIL] c++ 主版本非 GCC ${EXPECTED_GCC}' >&2; exit 1; }

  # 4. 验证 13 项核心工具全部就绪
  for tool in cmake ninja clangd clang-format clang-tidy include-what-you-use doxygen pre-commit gitlint ros2 colcon gdb ccache; do
    command -v \"\${tool}\" >/dev/null 2>&1 || { echo \"[FAIL] 缺失工具: \${tool}\" >&2; exit 1; }
  done

  # 5. 验证 gtest / benchmark 头文件就绪
  test -f /usr/include/gtest/gtest.h || { echo '[FAIL] 缺失 /usr/include/gtest/gtest.h' >&2; exit 1; }
  test -f /usr/include/benchmark/benchmark.h || { echo '[FAIL] 缺失 /usr/include/benchmark/benchmark.h' >&2; exit 1; }

  # 6. 真实运行一次 include-what-you-use 冒烟测试
  printf '#include <cstdint>\n#include <iostream>\nint main() { std::cout << sizeof(std::uint64_t); return 0; }\n' > /tmp/iwyu_smoke.cpp
  set +e
  iwyu_out=\$(include-what-you-use -std=c++17 /tmp/iwyu_smoke.cpp 2>&1)
  iwyu_rc=\$?
  set -e
  rm -f /tmp/iwyu_smoke.cpp
  if echo \"\${iwyu_out}\" | grep -q 'fatal error:'; then
    echo \"\${iwyu_out}\" >&2
    exit 1
  fi
  if [ \"\${iwyu_rc}\" -ne 0 ] && [ \"\${iwyu_rc}\" -ne 2 ]; then
    echo \"[FAIL] IWYU smoke test returned unexpected rc=\${iwyu_rc}:\" >&2
    echo \"\${iwyu_out}\" >&2
    exit 1
  fi
  echo '  [OK] /workspace 骨架、非交互 ROS 2、ldconfig、ccache、GCC ${EXPECTED_GCC}、GTest/GBench 与 IWYU 全部正常。'
"

if [[ "${QUICK_MODE}" == "true" ]]; then
  echo ">>> [PASS] 快速自测模式全部通过！"
  exit 0
fi

# ------------------------------------------------------------------------------
# [3/4] 容器内置通用 Makefile + 宿主机单包挂载到 /workspace/src/<name> 验证
# ------------------------------------------------------------------------------
echo ">>> [3/4] /workspace 通用 Makefile 编译与宿主机零污染挂载验证..."
if [[ -d "${REPO_ROOT}/src/example_cpp" ]]; then
  # 验证直接挂载宿主机单包目录到 /workspace/src/example_cpp 后，在 /workspace 执行 make & make test，且宿主机零产物污染
  HOST_PKG_DIR="${TMP_ROOT}/example_cpp"
  cp -a "${REPO_ROOT}/src/example_cpp" "${HOST_PKG_DIR}"
  chmod -R a+rX "${TMP_ROOT}"

  docker run --rm \
    -v "${HOST_PKG_DIR}:/workspace/src/example_cpp" \
    -w /workspace \
    "${DEV_IMAGE}" bash -lc '
      set -eo pipefail
      make >/dev/null
      make test >/dev/null
      test -x install/example_cpp/lib/example_cpp/talker
      test -x install/example_cpp/lib/example_cpp/listener
      test -f build/compile_commands.json
      ldd install/example_cpp/lib/example_cpp/talker | grep -q "librclcpp.so => /opt/ros/"
    '

  # 确认宿主机单包目录内没有被生成 build / install / log
  for dirty in build install log; do
    if [[ -e "${HOST_PKG_DIR}/${dirty}" ]]; then
      echo "[FAIL] 宿主机单包目录被污染，出现了 ${HOST_PKG_DIR}/${dirty}" >&2
      exit 1
    fi
  done
  echo "  [OK] 宿主机单包挂载至 /workspace/src/example_cpp 后 make / make test / ldd 通过，且宿主机零产物污染。"
else
  echo "  [SKIP] src/example_cpp 已移除，跳过内置示例包编译验证。"
fi

# ------------------------------------------------------------------------------
# [4/4] 沙箱全生命周期验证（install.sh -> doctor -> ls -> open --dry-run -> clean -> uninstall）
# ------------------------------------------------------------------------------
echo ">>> [4/4] 沙箱 CLI 全生命周期验证（不污染宿主机真实 ~/.local 与运行中容器）..."
SANDBOX_ORIGIN="${TMP_ROOT}/origin_repo"
SANDBOX_HOME="${TMP_ROOT}/home"
SANDBOX_PROJ="${TMP_ROOT}/dummy cpp project"
mkdir -p "${SANDBOX_ORIGIN}" "${SANDBOX_HOME}" "${SANDBOX_PROJ}"

cp -a "${REPO_ROOT}/." "${SANDBOX_ORIGIN}/"
rm -rf "${SANDBOX_ORIGIN}/.git"
git -C "${SANDBOX_ORIGIN}" init -b main >/dev/null
git -C "${SANDBOX_ORIGIN}" -c user.name=rosbox-test -c user.email=test@example.com add -A
git -C "${SANDBOX_ORIGIN}" -c user.name=rosbox-test -c user.email=test@example.com commit -m "test snapshot" >/dev/null

HOME="${SANDBOX_HOME}" \
ROSBOX_REPO_URL="${SANDBOX_ORIGIN}" \
ROSBOX_SKIP_VSCODE_EXT=1 \
  bash "${REPO_ROOT}/scripts/install.sh" >/dev/null

SANDBOX_CLI="${SANDBOX_HOME}/.local/bin/rosbox"
test -L "${SANDBOX_CLI}"
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" --version >/dev/null
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" doctor >/dev/null || true
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" ls >/dev/null
# 验证无参 open 默认指向 ros2-devbox/src/example_cpp
DEFAULT_OPEN_OUT="$(HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" open --dry-run)"
echo "${DEFAULT_OPEN_OUT}" | grep -q "Mount target: /workspace/src/example_cpp"
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" open "${SANDBOX_PROJ}" --dry-run >/dev/null

# 确认零侵入：目标项目目录（含空格路径）内未新增任何文件
if [[ -n "$(ls -A "${SANDBOX_PROJ}")" ]]; then
  echo "[FAIL] rosbox open 污染了目标项目目录 ${SANDBOX_PROJ}" >&2
  exit 1
fi

# 确认生成的 shim devcontainer.json 语法合法且挂载至 /workspace/src/<项目名> 与 /workspace/.vscode
SHIM_JSON="$(find "${SANDBOX_HOME}/.local/state/rosbox/projects" -path '*/dummy-cpp-project-*/.devcontainer/devcontainer.json' | head -n 1)"
test -f "${SHIM_JSON}"
SHIM_ROOT="$(cd "$(dirname "${SHIM_JSON}")/.." && pwd)"
test -f "${SHIM_ROOT}/.vscode/settings.json"
test -f "${SHIM_ROOT}/.vscode/tasks.json"
test -f "${SHIM_ROOT}/.vscode/launch.json"
python3 -c '
import json, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
assert cfg["workspaceFolder"] == "/workspace", cfg["workspaceFolder"]
assert "target=/workspace/src/dummy cpp project" in cfg["workspaceMount"], cfg["workspaceMount"]
assert any("target=/workspace/.vscode" in m for m in cfg.get("mounts", [])), cfg.get("mounts")
' "${SHIM_JSON}"

# 确认 uninstall 拒绝未知参数，不会误删
if HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" uninstall --dry-run >/dev/null 2>&1; then
  echo "[FAIL] rosbox uninstall 未拦截未知参数 --dry-run" >&2
  exit 1
fi

# 使用隔离 scope，确保 clean / uninstall 绝不触碰宿主机用户的其他真实容器
HOME="${SANDBOX_HOME}" ROSBOX_LABEL_SCOPE="rosbox-test-sandbox" "${SANDBOX_CLI}" clean >/dev/null
HOME="${SANDBOX_HOME}" ROSBOX_LABEL_SCOPE="rosbox-test-sandbox" "${SANDBOX_CLI}" uninstall >/dev/null
test ! -e "${SANDBOX_CLI}"
test ! -e "${SANDBOX_HOME}/.local/share/ros2-devbox"
echo "  [OK] install -> doctor -> ls -> open --dry-run（挂载 /workspace/src/<name>、零侵入）-> clean -> uninstall 全流程通过。"

# ------------------------------------------------------------------------------
# 可选步骤：挂载外部工程到 /workspace/src/<name> 执行联合验证
# ------------------------------------------------------------------------------
if [[ -n "${EXTRA_PROJECT}" ]]; then
  if [[ ! -d "${EXTRA_PROJECT}" ]]; then
    echo "[ERROR] --project 指定的目录不存在: ${EXTRA_PROJECT}" >&2
    exit 1
  fi
  PROJ_ABS="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${EXTRA_PROJECT}")"
  PROJ_NAME="$(basename "${PROJ_ABS}")"
  echo ">>> [附加] 挂载外部工程到 /workspace/src/${PROJ_NAME} 执行通用 make 与仓内 check 验证..."
  docker run --rm \
    -v "${PROJ_ABS}:/workspace/src/${PROJ_NAME}" \
    -w /workspace \
    "${DEV_IMAGE}" bash -lc "
      set -eo pipefail
      make >/dev/null
      if [ -f '/workspace/src/${PROJ_NAME}/Makefile' ]; then
        make -C '/workspace/src/${PROJ_NAME}' check
        make -C '/workspace/src/${PROJ_NAME}' clean
      fi
    "
  echo "  [OK] 外部工程 colcon 通用构建与仓内 check 联合回归通过。"
fi

echo ""
echo ">>> [PASS] ros2-devbox 本地全链路自测全部通过！"
