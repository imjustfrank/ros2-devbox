#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Install minimal VS Code host bridge extensions for ros2-devbox.
# Project-level C++ / ROS 2 / Git / AI extensions are installed inside the
# Dev Container via devcontainer.json so the host VS Code stays clean.
# ==============================================================================

OPTIONAL=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [--optional] [-h|--help]

Install the 3 required VS Code host bridge extensions:
  - ms-vscode-remote.remote-containers
  - ms-vscode-remote.remote-ssh
  - ms-azuretools.vscode-docker

Options:
  --optional    Warn and exit 0 if the 'code' CLI is not found in PATH
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --optional)
      OPTIONAL=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[ERROR] Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if ! command -v code >/dev/null 2>&1; then
  if [[ "${OPTIONAL}" == "true" ]]; then
    echo "[WARN] 'code' CLI not found in PATH; skipping VS Code host extension installation."
    echo "       Open VS Code -> Cmd+Shift+P (Ctrl+Shift+P on Linux/Win) ->"
    echo "       Shell Command: Install 'code' command in PATH"
    echo "       Then run: rosbox doctor --fix"
    exit 0
  else
    echo "[ERROR] 'code' CLI not found in PATH." >&2
    echo "        Open VS Code -> Cmd+Shift+P (Ctrl+Shift+P on Linux/Win) ->" >&2
    echo "        Shell Command: Install 'code' command in PATH" >&2
    exit 1
  fi
fi

HOST_EXTENSIONS=(
  "ms-vscode-remote.remote-containers"
  "ms-vscode-remote.remote-ssh"
  "ms-azuretools.vscode-docker"
)

echo ">>> Installing VS Code host bridge extensions..."
for ext in "${HOST_EXTENSIONS[@]}"; do
  echo "  -> ${ext}"
  code --install-extension "${ext}" --force
done

echo ">>> Done! Installed host extensions:"
code --list-extensions | grep -iE "^(ms-vscode-remote\.remote-containers|ms-vscode-remote\.remote-ssh|ms-azuretools\.vscode-docker)$" || true
