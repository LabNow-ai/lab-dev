#!/bin/sh
# vim:sw=2:ts=2:sts=2:et

set -eu

ME=$(basename "$0")
HOME_LITELLM="${HOME_LITELLM:-/opt/litellm}"

entrypoint_log() {
    if [ -z "${LITELLM_ENTRYPOINT_QUIET_LOGS:-}" ]; then
        echo "$@"
    fi
}

# If default config not exists. The Compose baseline always mounts an explicit config with PostgreSQL and Redis;
# this fallback remains only for backwards-compatible standalone use.
cd "$HOME_LITELLM"
if [ ! -f "config.yaml" ]; then
    entrypoint_log "$ME: Creating default config.yaml..."
    umask 077
    config_tmp="$(mktemp "${HOME_LITELLM}/config.yaml.tmp.XXXXXX")"
    trap 'if [ -n "${config_tmp:-}" ] && [ -e "$config_tmp" ]; then rm -f -- "$config_tmp"; fi' EXIT
    chmod 600 "$config_tmp"
    cat <<'EOF' > "$config_tmp"
model_list: []
EOF
    chmod 600 "$config_tmp"
    mv -f -- "$config_tmp" config.yaml
    config_tmp=""
fi
