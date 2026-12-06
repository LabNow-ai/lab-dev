#!/usr/bin/env bash
set -eu

# Ignis Server Startup Script
# This script handles bootstrap and health checks for the Ignis container

IGNIS_HOME="${IGNIS_HOME:-/root/.ignis}"
mkdir -pv "$IGNIS_HOME"

if [ "${IGNIS_WORKSPACE_MODE:-false}" = "true" ]; then
    if ! mountpoint -q /srv/ignis; then
        echo "Ignis workspace mode requires the Lab's persistent volume at /srv/ignis." >&2
        exit 1
    fi

    export VAULT_ROOT=/srv/ignis/vaults
    export DATA_ROOT=/srv/ignis/data
    export OBSIDIAN_ASSETS_PATH=/srv/ignis/obsidian-app
fi

VAULT_ROOT="${VAULT_ROOT:-/vaults}"
DATA_ROOT="${DATA_ROOT:-/app/data}"
OBSIDIAN_ASSETS_PATH="${OBSIDIAN_ASSETS_PATH:-/app/obsidian-app}"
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
exec /app/apps/ignis-server/scripts/entrypoint.sh "$@"
