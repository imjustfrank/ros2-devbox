#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ros2-devbox 本地全链路自测脚本（免推 GitHub Actions，一键在本地拉起容器实测）
# 100% 兼容 macOS 默认 Bash 3.2 与 Linux Bash 4/5。
#
# 用法：
#   ./scripts/test.sh [选项]
#   rosbox test [选项]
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

在本地拉起容器对 ros2-devbox 镜像、脚本、模板与 CLI 进行端到端验证（无需推送 GitHub Actions）。

选项:
      --pull             测试前先执行 docker pull 拉取远端最新镜像
      --build            测试前先在本地全量构建 base + develop 镜像（rosbox build --all）
      --build-dev        测试前先在本地增量构建 develop 镜像（rosbox build --develop）
      --quick            快速模式：仅运行 [1] 静态语法校验 + [2] 容器工具链冒烟测试
      --project <dir>    额外挂载指定 C++ 工程目录并执行 make check 验证（例如 ros2-cpp-template）
  -h, --help             显示帮助信息

示例:
  rosbox test                                          # 用当前本地镜像跑完整 4 步自测
  rosbox test --pull                                   # 拉取 GHCR 最新镜像并验证
  rosbox test --build-dev                              # 改完 Dockerfile.develop 后本地构建并自测
  rosbox test --quick                                  # 仅做静态校验 + 容器内工具链冒烟测试（约 2 秒）
  rosbox test --project /path/to/ros2-cpp-template     # 额外用真实 C++ 仓库验证 make check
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
EXPECTED_ROS_DISTRO="$(parse_base_arg "ROS_DISTRO")"
EXPECTED_GCC="${EXPECTED_GCC:-11}"
EXPECTED_ROS_DISTRO="${EXPECTED_ROS_DISTRO:-humble}"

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
  "${REPO_ROOT}/install.sh"
  "${REPO_ROOT}/bin/rosbox"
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
    root / "install.sh",
    root / "bin/rosbox",
    root / "scripts/build_image.sh",
    root / "scripts/install_host_extensions.sh",
    root / "scripts/test.sh",
]
# 排除注释行后检查 mapfile / readarray / declare -A / ${var,,}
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

json_files = [
    root / "config/devcontainer.template.json",
    root / "templates/workspace/.vscode/settings.json",
    root / "templates/workspace/.vscode/tasks.json",
    root / "templates/workspace/.vscode/launch.json",
]
for jf in json_files:
    json.loads(jf.read_text(encoding="utf-8"))

# 验证 template 替换后（含带空格路径与引号转义）仍为合法 JSON
tpl = (root / "config/devcontainer.template.json").read_text(encoding="utf-8")
def jesc(s):
    return json.dumps(s)[1:-1]
for k, v in [
    ("{{PROJECT_NAME}}", jesc("demo project")),
    ("{{IMAGE}}", jesc("ghcr.io/imjustfrank/rosbox:humble")),
    ("{{HOST_PROJECT_DIR}}", jesc("/tmp/my demo project")),
]:
    tpl = tpl.replace(k, v)
json.loads(tpl)

# 校验 XML
ET.parse(root / "templates/workspace/src/example_cpp/package.xml")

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
  echo "        请先执行 'rosbox test --pull' 拉取远端镜像，或 'rosbox test --build' 本地构建。" >&2
  exit 1
fi

"${ROSBOX_BIN}" shell "${REPO_ROOT}" -- bash -c "
  set -eo pipefail

  # 1. 验证非交互 shell 无需手动 source 即可找到 ros2、colcon、ccache 软链与预期 GCC 版本
  command -v ros2 >/dev/null 2>&1 || { echo '[FAIL] 非交互 shell PATH 缺失 ros2' >&2; exit 1; }
  ros2 --help >/dev/null
  test -L /usr/lib/ccache/g++ || { echo '[FAIL] 缺失 /usr/lib/ccache/g++ 软链' >&2; exit 1; }
  test -L /usr/lib/ccache/c++ || { echo '[FAIL] 缺失 /usr/lib/ccache/c++ 软链' >&2; exit 1; }
  ldconfig -p | grep -q 'librclcpp.so' || { echo '[FAIL] ldconfig 未注册 librclcpp.so（GDB F5 将缺少动态库）' >&2; exit 1; }

  # 2. 验证默认 gcc/g++/cc/c++ 均指向预期主版本（防 iwyu 依赖的 clang 劫持 c++）
  gxx_ver=\$(g++ --version | head -n 1)
  cxx_ver=\$(c++ --version | head -n 1)
  echo \"  g++: \${gxx_ver}\"
  echo \"  c++: \${cxx_ver}\"
  echo \"\${gxx_ver}\" | grep -q \" ${EXPECTED_GCC}\\.\" || { echo '[FAIL] g++ 主版本非 GCC ${EXPECTED_GCC}' >&2; exit 1; }
  echo \"\${cxx_ver}\" | grep -q \" ${EXPECTED_GCC}\\.\" || { echo '[FAIL] c++ 主版本非 GCC ${EXPECTED_GCC}（可能被 clang 覆盖）' >&2; exit 1; }

  # 3. 验证 13 项核心工具全部就绪
  for tool in cmake ninja clangd clang-format clang-tidy include-what-you-use doxygen pre-commit gitlint ros2 colcon gdb ccache; do
    command -v \"\${tool}\" >/dev/null 2>&1 || { echo \"[FAIL] 缺失工具: \${tool}\" >&2; exit 1; }
  done

  # 4. 验证 gtest / benchmark 头文件就绪
  test -f /usr/include/gtest/gtest.h || { echo '[FAIL] 缺失 /usr/include/gtest/gtest.h' >&2; exit 1; }
  test -f /usr/include/benchmark/benchmark.h || { echo '[FAIL] 缺失 /usr/include/benchmark/benchmark.h' >&2; exit 1; }

  # 5. 真实运行一次 include-what-you-use 冒烟测试（验证 libclang-common-13-dev 内置头 stddef.h 正常）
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
  echo '  [OK] 非交互 ROS 2 环境、ldconfig、ccache 软链、GCC ${EXPECTED_GCC}、GTest/GBench 与 IWYU 内置头全部正常。'
"

if [[ "${QUICK_MODE}" == "true" ]]; then
  echo ">>> [PASS] 快速自测模式全部通过！"
  exit 0
fi

# ------------------------------------------------------------------------------
# [3/4] ROS 2 工作区模板端到端验证（rosbox init + colcon build / test）
# ------------------------------------------------------------------------------
echo ">>> [3/4] ROS 2 工作区模板验证（rosbox init + colcon build & test）..."
WS_TEST_DIR="${TMP_ROOT}/ws_test"
"${ROSBOX_BIN}" init "${WS_TEST_DIR}" >/dev/null
chmod -R a+rX "${TMP_ROOT}" && chmod 0777 "${WS_TEST_DIR}"
"${ROSBOX_BIN}" shell "${WS_TEST_DIR}" -- bash -lc '
  set -eo pipefail
  make build >/dev/null
  make test >/dev/null
  test -x install/example_cpp/lib/example_cpp/talker
  test -x install/example_cpp/lib/example_cpp/listener
  test -f build/compile_commands.json
  # 验证无手动 source 时也可直接加载 librclcpp.so 启动 talker（模拟 GDB F5 启动）
  ldd install/example_cpp/lib/example_cpp/talker | grep -q "librclcpp.so => /opt/ros/"
'
echo "  [OK] example_cpp 编译、测试、动态库解析与 compile_commands.json 全部验证通过。"

# ------------------------------------------------------------------------------
# [4/4] 沙箱全生命周期验证（install.sh -> doctor -> ls -> open --dry-run -> clean -> uninstall）
# ------------------------------------------------------------------------------
echo ">>> [4/4] 沙箱 CLI 全生命周期验证（不污染宿主机真实 ~/.local 与运行中容器）..."
SANDBOX_ORIGIN="${TMP_ROOT}/origin_repo"
SANDBOX_HOME="${TMP_ROOT}/home"
SANDBOX_PROJ="${TMP_ROOT}/dummy cpp project"
mkdir -p "${SANDBOX_ORIGIN}" "${SANDBOX_HOME}" "${SANDBOX_PROJ}"

# 构造本地临时 git 源模拟远端仓库
cp -a "${REPO_ROOT}/." "${SANDBOX_ORIGIN}/"
rm -rf "${SANDBOX_ORIGIN}/.git"
git -C "${SANDBOX_ORIGIN}" init -b main >/dev/null
git -C "${SANDBOX_ORIGIN}" -c user.name=rosbox-test -c user.email=test@example.com add -A
git -C "${SANDBOX_ORIGIN}" -c user.name=rosbox-test -c user.email=test@example.com commit -m "test snapshot" >/dev/null

HOME="${SANDBOX_HOME}" \
ROSBOX_REPO_URL="${SANDBOX_ORIGIN}" \
ROSBOX_SKIP_VSCODE_EXT=1 \
  bash "${REPO_ROOT}/install.sh" >/dev/null

SANDBOX_CLI="${SANDBOX_HOME}/.local/bin/rosbox"
test -L "${SANDBOX_CLI}"
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" --version >/dev/null
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" doctor >/dev/null || true
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" ls >/dev/null
HOME="${SANDBOX_HOME}" "${SANDBOX_CLI}" open "${SANDBOX_PROJ}" --dry-run >/dev/null

# 确认零侵入：目标项目目录（含空格路径）内未新增任何文件
if [[ -n "$(ls -A "${SANDBOX_PROJ}")" ]]; then
  echo "[FAIL] rosbox open 污染了目标项目目录 ${SANDBOX_PROJ}" >&2
  exit 1
fi

# 确认生成的 shim devcontainer.json 语法合法
SHIM_JSON="$(find "${SANDBOX_HOME}/.local/state/rosbox/projects" -name devcontainer.json | head -n 1)"
test -f "${SHIM_JSON}"
python3 -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "${SHIM_JSON}"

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
echo "  [OK] install -> doctor -> ls -> open --dry-run（零侵入/空格路径）-> clean -> uninstall 全流程通过。"

# ------------------------------------------------------------------------------
# 可选步骤：挂载外部 C++ 工程执行 make check 联合回归
# ------------------------------------------------------------------------------
if [[ -n "${EXTRA_PROJECT}" ]]; then
  if [[ ! -d "${EXTRA_PROJECT}" ]]; then
    echo "[ERROR] --project 指定的目录不存在: ${EXTRA_PROJECT}" >&2
    exit 1
  fi
  echo ">>> [附加] 在容器内对外部工程运行 make check: ${EXTRA_PROJECT} ..."
  "${ROSBOX_BIN}" shell "${EXTRA_PROJECT}" -- bash -lc '
    set -euo pipefail
    make check
    make clean
  '
  echo "  [OK] 外部工程 make check 联合回归通过。"
fi

echo ""
echo ">>> [PASS] ros2-devbox 本地全链路自测全部通过！"
