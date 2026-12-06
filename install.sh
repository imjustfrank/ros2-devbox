#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ros2-devbox installer (supports curl -fsSL ... | bash and offline overrides)
#
# Environment overrides:
#   ROSBOX_REPO_URL         Git repository URL (default: GitHub upstream)
#   ROSBOX_BRANCH           Git branch to track (default: main)
#   ROSBOX_HOME             Install directory (default: ~/.local/share/ros2-devbox)
#   ROSBOX_BIN_DIR          CLI symlink dir (default: ~/.local/bin)
#   ROSBOX_SKIP_VSCODE_EXT  Set to 1 to skip VS Code host extension setup
# ==============================================================================

ROSBOX_REPO_URL="${ROSBOX_REPO_URL:-https://github.com/imjustfrank/ros2-devbox.git}"
ROSBOX_BRANCH="${ROSBOX_BRANCH:-main}"
ROSBOX_HOME="${ROSBOX_HOME:-${HOME}/.local/share/ros2-devbox}"
ROSBOX_BIN_DIR="${ROSBOX_BIN_DIR:-${HOME}/.local/bin}"
ROSBOX_SKIP_VSCODE_EXT="${ROSBOX_SKIP_VSCODE_EXT:-0}"

echo ">>> Installing ros2-devbox..."

# 1. Check required tools
missing_required=()
if ! command -v git >/dev/null 2>&1; then
  missing_required+=("git")
fi
if ! command -v python3 >/dev/null 2>&1; then
  missing_required+=("python3")
fi

if [[ ${#missing_required[@]} -gt 0 ]]; then
  echo "[ERROR] Missing required dependencies: ${missing_required[*]}" >&2
  echo "        Please install them and re-run the installer." >&2
  exit 1
fi

# 2. Check optional runtime tools (warn only, do not block install)
if ! command -v docker >/dev/null 2>&1; then
  echo "[WARN] 'docker' CLI not found in PATH."
  echo "       Install Docker Desktop (macOS/Windows) or Docker Engine (Linux) before running rosbox."
elif ! docker info >/dev/null 2>&1; then
  echo "[WARN] Docker daemon is not currently running. Start Docker before using rosbox."
fi

if ! command -v code >/dev/null 2>&1; then
  echo "[WARN] 'code' CLI not found in PATH."
  echo "       To use 'rosbox open', open VS Code -> Cmd+Shift+P (Ctrl+Shift+P on Linux/Win) ->"
  echo "       Shell Command: Install 'code' command in PATH"
fi

# 3. Clone or update ROSBOX_HOME
if [[ -d "${ROSBOX_HOME}/.git" ]]; then
  echo ">>> Updating existing installation at ${ROSBOX_HOME}..."
  GIT_TERMINAL_PROMPT=0 git -C "${ROSBOX_HOME}" pull --ff-only </dev/null
elif [[ -e "${ROSBOX_HOME}" ]]; then
  echo "[ERROR] ${ROSBOX_HOME} already exists and is not a git repository." >&2
  echo "        Please remove or move it, or set ROSBOX_HOME to another path." >&2
  exit 1
else
  echo ">>> Cloning ${ROSBOX_REPO_URL} (branch: ${ROSBOX_BRANCH}) into ${ROSBOX_HOME}..."
  mkdir -p "$(dirname "${ROSBOX_HOME}")"
  GIT_TERMINAL_PROMPT=0 git clone --branch "${ROSBOX_BRANCH}" --single-branch "${ROSBOX_REPO_URL}" "${ROSBOX_HOME}" </dev/null
fi

# Ensure CLI and helper scripts are executable
if [[ -f "${ROSBOX_HOME}/bin/rosbox" ]]; then
  chmod +x "${ROSBOX_HOME}/bin/rosbox"
else
  echo "[ERROR] Expected CLI not found at ${ROSBOX_HOME}/bin/rosbox" >&2
  exit 1
fi

if [[ -d "${ROSBOX_HOME}/scripts" ]]; then
  for script_file in "${ROSBOX_HOME}/scripts/"*.sh; do
    if [[ -f "${script_file}" ]]; then
      chmod +x "${script_file}"
    fi
  done
fi

# 4. Link rosbox into ROSBOX_BIN_DIR
mkdir -p "${ROSBOX_BIN_DIR}"
ln -sfn "${ROSBOX_HOME}/bin/rosbox" "${ROSBOX_BIN_DIR}/rosbox"
echo ">>> Linked ${ROSBOX_BIN_DIR}/rosbox -> ${ROSBOX_HOME}/bin/rosbox"

# 5. Check whether ROSBOX_BIN_DIR is in PATH
normalized_bin_dir="${ROSBOX_BIN_DIR%/}"
in_path=false
case ":${PATH}:" in
  *":${normalized_bin_dir}:"*|*":${normalized_bin_dir}/:"*)
    in_path=true
    ;;
esac

if [[ "${in_path}" == "false" ]]; then
  if [[ "${normalized_bin_dir}" == "${HOME}/.local/bin" ]]; then
    export_line='export PATH="$HOME/.local/bin:$PATH"'
  else
    export_line="export PATH=\"${normalized_bin_dir}:\$PATH\""
  fi
  echo ""
  echo "[WARN] ${ROSBOX_BIN_DIR} is not in your PATH."
  echo "       Add the following line to ~/.zshrc (macOS) or ~/.bashrc (Linux), then restart your shell:"
  echo "         ${export_line}"
fi

# 6. Install VS Code host bridge extensions (unless skipped)
if [[ "${ROSBOX_SKIP_VSCODE_EXT}" == "1" || "${ROSBOX_SKIP_VSCODE_EXT}" == "true" ]]; then
  echo ">>> Skipping VS Code host extension setup (ROSBOX_SKIP_VSCODE_EXT=${ROSBOX_SKIP_VSCODE_EXT})."
elif [[ -x "${ROSBOX_HOME}/scripts/install_host_extensions.sh" ]]; then
  "${ROSBOX_HOME}/scripts/install_host_extensions.sh" --optional </dev/null
fi

# 7. Next steps
cat <<EOF

>>> ros2-devbox installed successfully!

Next steps:
  1. Verify your environment:
       rosbox doctor
  2. Open any local C++ / ROS 2 project in a Dev Container (zero-intrusion):
       rosbox open /path/to/your-project
  3. Or scaffold a new ROS 2 workspace from template:
       rosbox init ./my-ros2-ws
EOF
