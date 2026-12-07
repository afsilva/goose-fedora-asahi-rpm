#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SOURCE_ROOT="${PROJECT_ROOT}/source"
GOOSE_DIR="${SOURCE_ROOT}/goose"
WORKTREE_DIR="${SOURCE_ROOT}/goose-build-worktree"
DIST_DIR="${PROJECT_ROOT}/dist"
RUN_DIR="${PROJECT_ROOT}/.run"
IMAGE_NAME="goose-fedora-desktop-builder:45"

REMOVE_OLD_ARTIFACTS=false
REMOVE_IMAGE=false
REMOVE_BUILD_CACHE=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Default cleanup removes only stale runtime state and the temporary build worktree.
It never removes source/goose, the Podman VM, or release artifacts.

Options:
  --old-artifacts   Remove RPMs except the newest version-release and regenerate checksums
  --image           Remove the local ${IMAGE_NAME} builder image
  --build-cache     Prune unused Podman build cache
  -h, --help        Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --old-artifacts) REMOVE_OLD_ARTIFACTS=true; shift ;;
    --image) REMOVE_IMAGE=true; shift ;;
    --build-cache) REMOVE_BUILD_CACHE=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ -f "${RUN_DIR}/build.pid" ]]; then
  pid="$(cat "${RUN_DIR}/build.pid" 2>/dev/null || true)"
  if [[ "${pid}" =~ ^[0-9]+$ ]] && kill -0 "${pid}" 2>/dev/null; then
    echo "Refusing cleanup: build is still running with PID ${pid}."
    exit 1
  fi
fi

rm -rf "${RUN_DIR}"

if [[ -d "${WORKTREE_DIR}" ]]; then
  if [[ -d "${GOOSE_DIR}/.git" ]]; then
    git -C "${GOOSE_DIR}" worktree remove --force "${WORKTREE_DIR}" >/dev/null 2>&1 || rm -rf "${WORKTREE_DIR}"
    git -C "${GOOSE_DIR}" worktree prune >/dev/null 2>&1 || true
  else
    rm -rf "${WORKTREE_DIR}"
  fi
fi

if [[ "${REMOVE_OLD_ARTIFACTS}" == true ]]; then
  mkdir -p "${DIST_DIR}"
  latest="$(find "${DIST_DIR}" -maxdepth 1 -type f -name 'goose-desktop-*.aarch64.rpm' -print | sort -V | tail -n1)"
  if [[ -n "${latest}" ]]; then
    find "${DIST_DIR}" -maxdepth 1 -type f -name 'goose-desktop-*.aarch64.rpm' ! -path "${latest}" -delete
    (
      cd "${DIST_DIR}"
      shasum -a 256 "$(basename "${latest}")" > SHA256SUMS
    )
  fi
fi

if [[ "${REMOVE_IMAGE}" == true ]]; then
  podman image rm "${IMAGE_NAME}" 2>/dev/null || true
fi

if [[ "${REMOVE_BUILD_CACHE}" == true ]]; then
  podman builder prune --force
fi

echo "Cleanup complete. Source checkout, Podman machines, and retained release artifacts were not removed."
