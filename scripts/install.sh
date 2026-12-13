#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ros2-devbox installer (supports `curl -fsSL ... | bash`)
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

# 1. Check required dependencies
missing_required=()
command -v git >/dev/null 2>&1 || missing_required+=("git")
command -v python3 >/dev/null 2>&1 || missing_required+=("python3")
if [[ ${#missing_required[@]} -gt 0 ]]; then
  echo "[ERROR] Missing required dependencies: ${missing_required[*]}" >&2
  exit 1
fi

# 2. Download or update ros2-devbox
if [[ -d "${ROSBOX_HOME}/.git" ]]; then
  echo "[1/3] Updating ros2-devbox..."
  GIT_TERMINAL_PROMPT=0 git -C "${ROSBOX_HOME}" pull -q --ff-only </dev/null
elif [[ -e "${ROSBOX_HOME}" ]]; then
  echo "[ERROR] ${ROSBOX_HOME} already exists and is not a git repository." >&2
  exit 1
else
  echo "[1/3] Downloading ros2-devbox..."
  mkdir -p "$(dirname "${ROSBOX_HOME}")"
  GIT_TERMINAL_PROMPT=0 git clone -q --branch "${ROSBOX_BRANCH}" --single-branch "${ROSBOX_REPO_URL}" "${ROSBOX_HOME}" </dev/null
fi

# 3. Install rosbox CLI symlink
echo "[2/3] Installing rosbox CLI..."
if [[ ! -f "${ROSBOX_HOME}/bin/rosbox" ]]; then
  echo "[ERROR] Expected CLI not found at ${ROSBOX_HOME}/bin/rosbox" >&2
  exit 1
fi
chmod +x "${ROSBOX_HOME}/bin/rosbox"
for script_file in "${ROSBOX_HOME}/scripts/"*.sh; do
  [[ -f "${script_file}" ]] && chmod +x "${script_file}"
done

mkdir -p "${ROSBOX_BIN_DIR}"
ln -sfn "${ROSBOX_HOME}/bin/rosbox" "${ROSBOX_BIN_DIR}/rosbox"

# 4. Check/install VS Code host bridge extensions (unless skipped)
if [[ "${ROSBOX_SKIP_VSCODE_EXT}" != "1" && "${ROSBOX_SKIP_VSCODE_EXT}" != "true" ]]; then
  echo "[3/3] Checking VS Code host extensions..."
  if [[ -x "${ROSBOX_HOME}/scripts/install_host_extensions.sh" ]]; then
    "${ROSBOX_HOME}/scripts/install_host_extensions.sh" --optional </dev/null
  fi
fi

# 5. Warn only if runtime prerequisites or PATH need attention
if ! command -v docker >/dev/null 2>&1; then
  echo "[WARN] 'docker' not found in PATH. Install Docker / OrbStack before running rosbox."
elif ! docker info >/dev/null 2>&1; then
  echo "[WARN] Docker daemon is not running. Start Docker before running rosbox."
fi

normalized_bin_dir="${ROSBOX_BIN_DIR%/}"
case ":${PATH}:" in
  *":${normalized_bin_dir}:"*|*":${normalized_bin_dir}/:"*) ;;
  *)
    if [[ "${normalized_bin_dir}" == "${HOME}/.local/bin" ]]; then
      echo '[WARN] Add to ~/.zshrc or ~/.bashrc: export PATH="$HOME/.local/bin:$PATH"'
    else
      echo "[WARN] Add to ~/.zshrc or ~/.bashrc: export PATH=\"${normalized_bin_dir}:\$PATH\""
    fi
    ;;
esac

echo "Done! Run 'rosbox open <project-dir>' or 'rosbox doctor' to get started."
