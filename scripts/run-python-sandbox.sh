#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -- "${SCRIPT_DIR}/.." && pwd)
CONFIG_TEMPLATE="${REPO_ROOT}/config/python-sandbox.cfg"
WORKSPACE="${REPO_ROOT}/workspace"
CHROOT_ROOT="${REPO_ROOT}/sandbox/rootfs"

usage() {
  cat <<'EOF'
Usage: scripts/run-python-sandbox.sh <script-path-relative-to-workspace> [args...]

Runs the given Python script inside an nsjail instance that exposes only the
workspace directory and a constrained Python interpreter.
EOF
}

if [[ $# -lt 1 ]]; then
  usage
  exit 1
fi

if [[ ! -f "${CONFIG_TEMPLATE}" ]]; then
  echo "missing config template at ${CONFIG_TEMPLATE}" >&2
  exit 1
fi

mkdir -p "${CHROOT_ROOT}/"{dev,tmp,work,nix,bin,etc}
mkdir -p "${CHROOT_ROOT}/nix/store"

script_rel=$1
shift

host_script=$(realpath -m "${WORKSPACE}/${script_rel}")

if [[ ! -f "${host_script}" ]]; then
  echo "script ${script_rel} was not found inside workspace ${WORKSPACE}" >&2
  exit 1
fi

case "${host_script}" in
  "${WORKSPACE}"/*) ;;
  *)
    echo "script must live within ${WORKSPACE}" >&2
    exit 1
    ;;
esac

python_bin=${PYTHON_SANDBOX_BIN:-}
if [[ -z "${python_bin}" ]]; then
  python_bin=$(command -v python3 || true)
fi

if [[ -z "${python_bin}" || ! -x "${python_bin}" ]]; then
  echo "Unable to resolve a Python binary; run inside 'nix develop' or set PYTHON_SANDBOX_BIN" >&2
  exit 1
fi

nsjail_bin=${NSJAIL_BIN:-$(command -v nsjail)}
if [[ -z "${nsjail_bin}" ]]; then
  echo "nsjail binary not found. Enter the Nix shell (nix develop) first." >&2
  exit 1
fi

python_dir=$(dirname "${python_bin}")
workspace_uid=$(stat -c '%u' "${WORKSPACE}")
workspace_gid=$(stat -c '%g' "${WORKSPACE}")
tmp_cfg=$(mktemp)
trap 'rm -f "${tmp_cfg}"' EXIT

sed \
  -e "s|__HOST_UID__|${workspace_uid}|g" \
  -e "s|__HOST_GID__|${workspace_gid}|g" \
  "${CONFIG_TEMPLATE}" > "${tmp_cfg}"

jail_script="/work/${host_script#"${WORKSPACE}/"}"

exec "${nsjail_bin}" \
  --chroot "${CHROOT_ROOT}" \
  --mount "none:/tmp:tmpfs:size=134217728" \
  --bindmount_ro "/nix/store" \
  --bindmount "${WORKSPACE}:/work" \
  --bindmount_ro "/dev/null:/dev/null" \
  --bindmount_ro "/dev/urandom:/dev/urandom" \
  --config "${tmp_cfg}" \
  --env "PATH=${python_dir}" \
  --env "HOME=/work" \
  --env "PYTHONNOUSERSITE=1" \
  -- \
  "${python_bin}" "${jail_script}" "$@"
