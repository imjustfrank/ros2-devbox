#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Unified local Docker image builder and stale container/layer cleaner for rosbox.
#   - Builds ghcr.io/imjustfrank/rosbox-base:<tag> (docker/Dockerfile.base)
#   - Builds ghcr.io/imjustfrank/rosbox:<tag>      (docker/Dockerfile.develop)
#   - Context for both builds is ${REPO_ROOT} (filtered by root .dockerignore).
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DOCKER_DIR="${REPO_ROOT}/docker"
DOCKERFILE_BASE="${DOCKER_DIR}/Dockerfile.base"
DOCKERFILE_DEVELOP="${DOCKER_DIR}/Dockerfile.develop"

parse_arg() {
  local key="$1"
  local file="$2"
  if [[ ! -f "${file}" ]]; then
    return 0
  fi
  grep -E "^ARG[[:space:]]+${key}=" "${file}" | head -n 1 | cut -d'=' -f2- | tr -d '[:space:]"'\''' || true
}

# Split an image reference (repo[:tag]) into repo and tag (respecting registry port).
split_image_repo() {
  local ref="$1"
  local last_segment="${ref##*/}"
  if [[ "${last_segment}" == *:* ]]; then
    printf "%s\n" "${ref%:*}"
  else
    printf "%s\n" "${ref}"
  fi
}

split_image_tag() {
  local ref="$1"
  local last_segment="${ref##*/}"
  if [[ "${last_segment}" == *:* ]]; then
    printf "%s\n" "${ref##*:}"
  fi
}

DEFAULT_BASE_IMAGE="${ROSBOX_BASE_IMAGE:-ghcr.io/imjustfrank/rosbox-base:humble}"
DEFAULT_DEV_IMAGE="${ROSBOX_IMAGE:-ghcr.io/imjustfrank/rosbox:humble}"

BASE_IMAGE_REPO="$(split_image_repo "${DEFAULT_BASE_IMAGE}")"
DEV_IMAGE_REPO="$(split_image_repo "${DEFAULT_DEV_IMAGE}")"

ROS_DISTRO="$(parse_arg "ROS_DISTRO" "${DOCKERFILE_BASE}")"
UBUNTU_VERSION="$(parse_arg "UBUNTU_VERSION" "${DOCKERFILE_BASE}")"

ENV_DEV_TAG="$(split_image_tag "${DEFAULT_DEV_IMAGE}")"
IMAGE_TAG="${ENV_DEV_TAG:-${ROS_DISTRO:-humble}}"

BUILD_BASE=false
BUILD_DEVELOP=false
INTERACTIVE=false
CLEAN_OLD=true
FORCE_CLEAN_RUNNING=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Default (no flags): build ${DEV_IMAGE_REPO}:${IMAGE_TAG} (auto-building base if missing),
then remove stopped rosbox-managed containers and prune dangling image layers.

Options:
  -b, --base          Build base image (${BASE_IMAGE_REPO}:${IMAGE_TAG})
  -d, --develop       Build develop image (${DEV_IMAGE_REPO}:${IMAGE_TAG})
  -a, --all           Build both base and develop images in order
  -i, --interactive   Interactively choose which image(s) to build
  -t, --tag <tag>     Override image tag label only (default: ${IMAGE_TAG})
      --force-clean   Also stop and remove currently running rosbox-managed containers
      --no-clean      Keep existing rosbox-managed containers and dangling layers
  -h, --help          Show this help message

Examples:
  $(basename "$0")                 # Build develop (and base if missing) + cleanup
  $(basename "$0") --base          # Build base only
  $(basename "$0") --all           # Build base + develop + cleanup
  $(basename "$0") -t devtest -a   # Build with custom image tag
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -b|--base)
      BUILD_BASE=true
      shift
      ;;
    -d|--develop)
      BUILD_DEVELOP=true
      shift
      ;;
    -a|--all)
      BUILD_BASE=true
      BUILD_DEVELOP=true
      shift
      ;;
    -i|--interactive)
      INTERACTIVE=true
      shift
      ;;
    -t|--tag)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "[ERROR] --tag requires a value." >&2
        exit 1
      fi
      IMAGE_TAG="$2"
      shift 2
      ;;
    --force-clean)
      FORCE_CLEAN_RUNNING=true
      shift
      ;;
    --no-clean)
      CLEAN_OLD=false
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

if ! command -v docker >/dev/null 2>&1; then
  echo "[ERROR] 'docker' CLI not found in PATH." >&2
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "[ERROR] Docker daemon is not reachable. Please start Docker and retry." >&2
  exit 1
fi

if [[ "${INTERACTIVE}" == "true" ]]; then
  echo "Detected Dockerfile.base config: Ubuntu=${UBUNTU_VERSION:-unknown}, ROS_DISTRO=${ROS_DISTRO:-unknown}"
  echo "Select image(s) to build:"
  echo "  1) develop only (default)"
  echo "  2) base only"
  echo "  3) base + develop"
  choice=""
  read -r -p "Enter choice [1/2/3, default 1]: " choice || choice=""
  case "${choice:-1}" in
    1)
      BUILD_BASE=false
      BUILD_DEVELOP=true
      ;;
    2)
      BUILD_BASE=true
      BUILD_DEVELOP=false
      ;;
    3)
      BUILD_BASE=true
      BUILD_DEVELOP=true
      ;;
    *)
      echo "[ERROR] Invalid choice: ${choice}" >&2
      exit 1
      ;;
  esac
fi

if [[ "${BUILD_BASE}" == "false" && "${BUILD_DEVELOP}" == "false" ]]; then
  BUILD_DEVELOP=true
fi

BASE_IMAGE="${BASE_IMAGE_REPO}:${IMAGE_TAG}"
DEV_IMAGE="${DEV_IMAGE_REPO}:${IMAGE_TAG}"

echo ">>> Target tag: ${IMAGE_TAG}"

# Auto-enable base build when building develop and base image is missing locally.
if [[ "${BUILD_DEVELOP}" == "true" && "${BUILD_BASE}" == "false" ]]; then
  if ! docker image inspect "${BASE_IMAGE}" >/dev/null 2>&1; then
    echo ">>> [INFO] Local base image '${BASE_IMAGE}' not found; enabling base build automatically."
    BUILD_BASE=true
  fi
fi

if [[ "${BUILD_BASE}" == "true" ]]; then
  if [[ ! -f "${DOCKERFILE_BASE}" ]]; then
    echo "[ERROR] Dockerfile not found: ${DOCKERFILE_BASE}" >&2
    exit 1
  fi
  echo ">>> [base] Building ${BASE_IMAGE} (context: ${REPO_ROOT})..."
  docker build \
    -t "${BASE_IMAGE}" \
    -f "${DOCKERFILE_BASE}" \
    "${REPO_ROOT}"
fi

if [[ "${BUILD_DEVELOP}" == "true" ]]; then
  if [[ ! -f "${DOCKERFILE_DEVELOP}" ]]; then
    echo "[ERROR] Dockerfile not found: ${DOCKERFILE_DEVELOP}" >&2
    exit 1
  fi
  echo ">>> [develop] Building ${DEV_IMAGE} (BASE_IMAGE=${BASE_IMAGE}, context: ${REPO_ROOT})..."
  docker build \
    --build-arg "BASE_IMAGE=${BASE_IMAGE}" \
    -t "${DEV_IMAGE}" \
    -f "${DOCKERFILE_DEVELOP}" \
    "${REPO_ROOT}"
fi

if [[ "${CLEAN_OLD}" == "true" ]]; then
  echo ">>> [clean] Removing stale rosbox-managed containers and dangling image layers..."
  containers_to_remove=()
  if [[ "${FORCE_CLEAN_RUNNING}" == "true" ]]; then
    while IFS= read -r cid; do
      [[ -n "${cid}" ]] && containers_to_remove+=("${cid}")
    done < <(docker ps -aq --filter "label=rosbox.managed=true")
  else
    for st in exited created dead; do
      while IFS= read -r cid; do
        [[ -n "${cid}" ]] && containers_to_remove+=("${cid}")
      done < <(docker ps -aq --filter "label=rosbox.managed=true" --filter "status=${st}")
    done
    running_cids="$(docker ps -q --filter "label=rosbox.managed=true" || true)"
    if [[ -n "${running_cids}" ]]; then
      echo "  [WARN] Active rosbox container(s) left running (re-run with --force-clean or rebuild in VS Code to switch images)."
    fi
  fi

  if [[ ${#containers_to_remove[@]} -gt 0 ]]; then
    echo "  -> Removing managed containers: ${containers_to_remove[*]}"
    docker rm -f "${containers_to_remove[@]}" >/dev/null
  else
    echo "  -> No stopped rosbox-managed containers to remove."
  fi

  docker image prune -f >/dev/null || true
fi

echo ">>> Build complete! Current rosbox images:"
docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}\t{{.CreatedSince}}" \
  | grep -E "^REPOSITORY|rosbox|${BASE_IMAGE_REPO}|${DEV_IMAGE_REPO}" || true
