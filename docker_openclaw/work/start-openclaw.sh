#!/usr/bin/env bash
set -eu

export OPENCLAW_HIDE_BANNER=${OPENCLAW_HIDE_BANNER:-1}

mkdir -pv "${OPENCLAW_STATE_DIR}"

# Source helper functions.
. /opt/openclaw/script-setup-openclaw.sh

disable_auth="${OPENCLAW_DISABLE_AUTH:-0}"

resolve_control_ui_base_path() {
    local prefix="${1:-}"
    [ -n "$prefix" ] || return 0

    node -e '
        const prefix = process.argv[1];
        function invalid() {
            console.error("Invalid URL_PREFIX: expected an absolute path without unsafe segments");
            process.exit(1);
        }

        if (!prefix.startsWith("/") || prefix.startsWith("//") || /[\\\x00-\x20\x7f?#]/.test(prefix)) {
            invalid();
        }
        for (const segment of prefix.split("/")) {
            let decoded;
            try {
                decoded = decodeURIComponent(segment);
            } catch {
                invalid();
            }
            if (decoded === "." || decoded === ".." || /[\/\\%\x00-\x20\x7f]/.test(decoded)) {
                invalid();
            }
        }
        console.log(prefix.replace(/\/+$/, "") + "/openclaw");
    ' -- "$prefix"
}

bootstrap() {
    mkdir -p "$(dirname "$OPENCLAW_CONFIG_PATH")"

    jq -n \
        --arg plugin_root "$OPENCLAW_PLUGINS_ROOT" \
        '{
            plugins: {
                load: {
                    paths: [$plugin_root]
                }
            },
            gateway: {
                controlUi: {
                    dangerouslyAllowHostHeaderOriginFallback: true
                }
            }
        }' > "$OPENCLAW_CONFIG_PATH"
}

update_config() {
    local base_path
    local plugins_json
    local use_trusted_proxy
    local gateway_token
    local default_proxies
    local trusted_proxies
    local tmp

    base_path="$(resolve_control_ui_base_path "${URL_PREFIX:-}")"
    plugins_json="$(list_downloaded_plugins)"
    plugins_json="${plugins_json:-[]}"

    use_trusted_proxy="${OPENCLAW_USE_TRUSTED_PROXY_AUTH:-$( [ -n "${URL_PREFIX:-}" ] && echo true || echo false )}"
    gateway_token="${OPENCLAW_GATEWAY_TOKEN:-openclaw}"

    default_proxies='["0.0.0.0/0","::/0"]'
    trusted_proxies="${OPENCLAW_GATEWAY_TRUSTED_PROXIES:-$default_proxies}"

    tmp="$(mktemp "${OPENCLAW_CONFIG_PATH}.XXXXXX")"

    jq \
        --arg base_path "$base_path" \
        --arg disable_auth "$disable_auth" \
        --argjson plugins "$plugins_json" \
        --arg token "$gateway_token" \
        --arg use_proxy "$use_trusted_proxy" \
        --arg trusted_proxies "$trusted_proxies" \
        '
        def plugin_entries:
            reduce $plugins[] as $p ({}; .[$p] = {enabled: true});

        .gateway.mode //= "local"
        | .plugins.entries |= ((. // {}) + plugin_entries)
        | del(.gateway.controlUi.dangerouslyDisableDeviceAuth)
        | if $base_path != "" then .gateway.controlUi.basePath = $base_path else . end
        | if $disable_auth == "1" then
            .gateway.auth.mode = "none"
            | .gateway.bind = "loopback"
            | del(.gateway.auth.token, .gateway.auth.password, .gateway.auth.trustedProxy, .gateway.trustedProxies)
          else
            .gateway.trustedProxies = ($trusted_proxies | fromjson)
            | if $use_proxy == "true" then
                .gateway.auth.mode = "trusted-proxy"
                | .gateway.auth.trustedProxy.userHeader = "x-auth-request-user"
                | .gateway.auth.trustedProxy.requiredHeaders = []
                | .gateway.auth.trustedProxy.allowLoopback = true
                | del(.gateway.auth.token, .gateway.auth.password)
              else
                .gateway.auth.mode = "token"
                | .gateway.auth.token = $token
                | del(.gateway.auth.trustedProxy, .gateway.auth.password)
              end
          end
        ' \
        "$OPENCLAW_CONFIG_PATH" > "$tmp"

    mv "$tmp" "$OPENCLAW_CONFIG_PATH"

    echo "[OK] Configuration synchronized"
}

 /opt/utils/script-localize.sh "${PROFILE_LOCALIZE:-default}"

[ -f "$OPENCLAW_CONFIG_PATH" ] || bootstrap

update_config

if [ $# -eq 0 ]; then
    set -- gateway
fi

if command -v "$1" >/dev/null 2>&1; then
    exec "$@"
elif [ "$1" = "gateway" ]; then
    shift
    gateway_bind="${OPENCLAW_GATEWAY_BIND:-lan}"
    if [ "$disable_auth" = "1" ]; then
        gateway_bind="loopback"
    fi
    exec openclaw gateway \
        --bind "$gateway_bind" \
        --port "${OPENCLAW_GATEWAY_PORT:-18789}" \
        --allow-unconfigured \
        "$@"
else
    exec openclaw "$@"
fi
