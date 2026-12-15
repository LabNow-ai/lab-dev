#!/usr/bin/env bash
set -Eeuo pipefail

# Environment, secrets and config.yaml are prepared by /opt/litellm/docker-entrypoint.sh
# via the scripts in /opt/litellm/docker-entrypoint.d/ before this script is executed.

# If no arguments are passed, start litellm proxy with defaults
if [ $# -eq 0 ]; then
    set -- --config config.yaml --port "${LITELLM_PORT:-4000}" --host "${LITELLM_HOST:-0.0.0.0}"
fi

# Route execution: run command directly if it exists, otherwise wrap with litellm
if command -v "$1" >/dev/null 2>&1; then
    exec "$@"
else
    exec litellm "$@"
fi
