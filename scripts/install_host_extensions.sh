#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Install minimal VS Code host bridge extensions for ros2-devbox.
# Only installs missing extensions and stays silent unless something fails.
# ==============================================================================

OPTIONAL=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [--optional] [-h|--help]

Install the 3 required VS Code host bridge extensions if missing:
  - ms-vscode-remote.remote-containers
  - ms-vscode-remote.remote-ssh
  - ms-azuretools.vscode-docker
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --optional) OPTIONAL=true; shift ;;
    -h|--help)  usage; exit 0 ;;
    *)          echo "[ERROR] Unknown option: $1" >&2; exit 1 ;;
  esac
done

if ! command -v code >/dev/null 2>&1; then
  if [[ "${OPTIONAL}" == "true" ]]; then
    echo "[WARN] 'code' CLI not found in PATH; skipped VS Code extensions (run 'rosbox doctor --fix' later)."
    exit 0
  fi
  echo "[ERROR] 'code' CLI not found in PATH. In VS Code, run: Shell Command: Install 'code' command in PATH." >&2
  exit 1
fi

HOST_EXTENSIONS=(
  "ms-vscode-remote.remote-containers"
  "ms-vscode-remote.remote-ssh"
  "ms-azuretools.vscode-docker"
)

installed="$(code --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"

for ext in "${HOST_EXTENSIONS[@]}"; do
  ext_lc="$(printf "%s" "${ext}" | tr '[:upper:]' '[:lower:]')"
  if printf "%s\n" "${installed}" | grep -Fxq "${ext_lc}"; then
    continue
  fi
  echo "  Installing VS Code extension: ${ext}..."
  if ! out="$(code --install-extension "${ext}" 2>&1)"; then
    echo "[ERROR] Failed to install VS Code extension '${ext}':" >&2
    echo "${out}" >&2
    exit 1
  fi
done
