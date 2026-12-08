#!/usr/bin/env bash
set -eu

# Ignis Server Startup Script
# This script handles bootstrap and health checks for the Ignis container

IGNIS_HOME="${IGNIS_HOME:-/root/.ignis}"
mkdir -pv "$IGNIS_HOME"

IGNIS_WORKSPACE_ROOT="${IGNIS_WORKSPACE_ROOT:-/srv/ignis}"

if [ "${IGNIS_WORKSPACE_MODE:-false}" = "true" ]; then
    if ! mountpoint -q "$IGNIS_WORKSPACE_ROOT"; then
        echo "Ignis workspace mode requires a persistent volume at $IGNIS_WORKSPACE_ROOT." >&2
        exit 1
    fi
fi

export VAULT_ROOT="${VAULT_ROOT:-$IGNIS_WORKSPACE_ROOT/vaults}"
export DATA_ROOT="${DATA_ROOT:-$IGNIS_WORKSPACE_ROOT/data}"
export OBSIDIAN_ASSETS_PATH="${OBSIDIAN_ASSETS_PATH:-/opt/ignis/obsidian-app}"
mkdir -pv "$VAULT_ROOT" "$DATA_ROOT" "$OBSIDIAN_ASSETS_PATH"

# Best effort for read-only mounts or root_squash filesystems.
chown -R "${PUID:-1000}:${PGID:-1000}" \
    "$VAULT_ROOT" "$DATA_ROOT" "$OBSIDIAN_ASSETS_PATH" 2>/dev/null || true

# Healthcheck function
healthcheck() {
    port="${PORT:-8080}"
    if curl -fsS --max-time 3 "http://127.0.0.1:${port}" >/dev/null 2>&1; then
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
