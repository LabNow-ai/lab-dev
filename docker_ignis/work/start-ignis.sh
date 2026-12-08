#!/usr/bin/env bash
set -eu

# Ignis Server Startup Script
# This script handles bootstrap and health checks for the Ignis container

OB_HOME="${OB_HOME:-/root/.ignis}"
mkdir -pv "$OB_HOME"

OB_WORKSPACE_ROOT="${OB_WORKSPACE_ROOT:-/root/workspaces/obsidian/.ob}"

export TZ="${TZ:-Asia/Shanghai}"
export PORT="${OB_PORT:-${PORT:-8080}}"
export PUID="${PUID:-1000}"
export PGID="${PGID:-1000}"
export OBSIDIAN_VERSION="${OB_VERSION:-${OBSIDIAN_VERSION:-${OB_OBSIDIAN_PIN:-1.15.1}}}"
export VAULT_ROOT="${OB_VAULT_ROOT:-${VAULT_ROOT:-/root/workspaces/obsidian}}"
export DATA_ROOT="${OB_DATA_ROOT:-${DATA_ROOT:-$OB_WORKSPACE_ROOT/data}}"
export OBSIDIAN_ASSETS_PATH="${OB_ASSETS_PATH:-${OBSIDIAN_ASSETS_PATH:-/opt/ignis/obsidian-app}}"

case "$VAULT_ROOT" in
    /root/*) chmod o+x /root ;;
esac

mkdir -pv "$VAULT_ROOT" "$DATA_ROOT" "$OBSIDIAN_ASSETS_PATH"

# Best effort for read-only mounts or root_squash filesystems.
chown -R "${PUID:-1000}:${PGID:-1000}" \
    "$VAULT_ROOT" "$DATA_ROOT" "$OBSIDIAN_ASSETS_PATH" 2>/dev/null || true

# Healthcheck function
healthcheck() {
    OB_CHECK_PORT="${OB_PORT:-${PORT:-8080}}"
    if curl -fsS --max-time 3 "http://127.0.0.1:${OB_CHECK_PORT}" >/dev/null 2>&1; then
        exit 0
    fi
    exit 1
}

# Run healthcheck if requested
if [ "${1:-}" = "healthcheck" ]; then
    healthcheck
fi

# Run the original entrypoint
exec /opt/ignis/apps/ignis-server/scripts/entrypoint.sh "$@"
