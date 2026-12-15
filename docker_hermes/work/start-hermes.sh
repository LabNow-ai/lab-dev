#!/usr/bin/env bash
set -eu

HERMES_HOME="${HERMES_HOME:-/root/.hermes}"
mkdir -pv "$HERMES_HOME"

startup_mode="${1:-all}"
webapp_host="${HERMES_WEBAPP_HOST:-${HERMES_DASHBOARD_HOST:-0.0.0.0}}"
webapp_port="${HERMES_WEBAPP_PORT:-${HERMES_DASHBOARD_PORT:-9119}}"

# ── healthcheck ────────────────────────────────────────────────────────────────
healthcheck() {
    port="${HERMES_WEBAPP_PORT:-${HERMES_DASHBOARD_PORT:-9119}}"
    if curl -fsS --max-time 3 "http://127.0.0.1:${port}/" >/dev/null 2>&1; then
        exit 0
    fi
    pgrep -f '[h]ermes webapp' >/dev/null 2>&1 && exit 0
    pgrep -f '[h]ermes gateway' >/dev/null 2>&1 && exit 0
    exit 1
}

# ── bootstrap ─────────────────────────────────────────────────────────────────
bootstrap_lock_dir="$HERMES_HOME/.hermes-bootstrap.lock"
bootstrap_marker="$HERMES_HOME/.hermes-bootstrap-v2.complete"

seed_one() {
    local dest=$1 src=$2
    [ -f "$HERMES_HOME/$dest" ] && return 0
    [ -f "/opt/hermes/$src" ] && cp "/opt/hermes/$src" "$HERMES_HOME/$dest"
    return 0
}

run_bootstrap() {
    for sub in cron sessions logs hooks memories skills skins plans workspace home pairing platforms/pairing logs/gateways; do
        mkdir -pv "$HERMES_HOME/$sub"
    done
    seed_one ".env" ".env.example"
    seed_one "config.yaml" "cli-config.yaml.example"
    seed_one "SOUL.md" "docker/SOUL.md"
    [ -f "$HERMES_HOME/.env" ] && chmod 600 "$HERMES_HOME/.env" 2>/dev/null || true
    [ ! -e /opt/data ] && ln -s "$HERMES_HOME" /opt/data 2>/dev/null || true

    if [ -f "$HERMES_HOME/config.yaml" ]; then
        python3 -m scripts.docker_config_migrate || { echo "[start-hermes] config migration failed" >&2; return 1; }
    fi

    if [ "$startup_mode" = "all" ] || [ "$startup_mode" = "webapp" ] || [ "$startup_mode" = "dashboard" ]; then
        if ! HERMES_HOME="$HERMES_HOME" HOME="$HERMES_HOME" python3 - "$webapp_host" "$webapp_port" <<'PY'
import sys
from hermes_cli.config import load_config, save_config

config = load_config()
webapp = config.get("webapp")
webapp = dict(webapp) if isinstance(webapp, dict) else {}
webapp.update(enabled=True, host=sys.argv[1], port=int(sys.argv[2]))
config["webapp"] = webapp
save_config(config)
PY
        then
            echo "[start-hermes] Webapp config setup failed" >&2
            return 1
        fi
    fi

    if [ ! -f "$HERMES_HOME/auth.json" ] && [ -n "${HERMES_AUTH_JSON_BOOTSTRAP:-}" ]; then
        printf '%s' "$HERMES_AUTH_JSON_BOOTSTRAP" > "$HERMES_HOME/auth.json"
        chmod 600 "$HERMES_HOME/auth.json"
    fi
    if [ ! -f "$HERMES_HOME/gateway_state.json" ] && [ "${HERMES_GATEWAY_BOOTSTRAP_STATE:-}" = "running" ]; then
        printf '{"gateway_state":"running"}\n' > "$HERMES_HOME/gateway_state.json"
        chmod 644 "$HERMES_HOME/gateway_state.json"
    fi

    if [ -d "/opt/hermes/skills" ]; then
        python3 -m tools.skills_sync || { echo "[start-hermes] skills sync failed" >&2; return 1; }
    fi
    touch "$bootstrap_marker"
}

while [ ! -f "$bootstrap_marker" ]; do
    if mkdir "$bootstrap_lock_dir" 2>/dev/null; then
        printf '%s\n' "$$" > "$bootstrap_lock_dir/pid"
        [ ! -f "$bootstrap_marker" ] && run_bootstrap
        rmdir "$bootstrap_lock_dir" 2>/dev/null || true
        break
    fi
    lock_pid=""
    [ -f "$bootstrap_lock_dir/pid" ] && lock_pid=$(cat "$bootstrap_lock_dir/pid" 2>/dev/null || true)
    if [ -n "$lock_pid" ] && ! kill -0 "$lock_pid" 2>/dev/null; then
        rm -rf "$bootstrap_lock_dir"
        continue
    fi
    sleep 0.1
done

# ── path detection ────────────────────────────────────────────────────────────
detect_hermes_path() {
    python3 - "$1" <<'PY' 2>/dev/null || true
import pathlib, sys
try:
    import hermes_cli
except Exception:
    raise SystemExit(0)
path = pathlib.Path(hermes_cli.__file__).resolve().parent / sys.argv[1]
if path.exists():
    print(path)
PY
}

if [ -z "${HERMES_WEB_DIST:-}" ] || [ ! -d "${HERMES_WEB_DIST:-}" ]; then
    d=$(detect_hermes_path web_dist); [ -n "$d" ] && export HERMES_WEB_DIST="$d"
fi
if [ -z "${HERMES_TUI_DIR:-}" ] || [ ! -d "${HERMES_TUI_DIR:-}" ]; then
    d=$(detect_hermes_path tui_dist); [ -n "$d" ] && export HERMES_TUI_DIR="$d"
fi
if [ -z "${AGENT_BROWSER_EXECUTABLE_PATH:-}" ] && [ -n "${PLAYWRIGHT_BROWSERS_PATH:-}" ] && [ -d "$PLAYWRIGHT_BROWSERS_PATH" ]; then
    browser_bin=$(find "$PLAYWRIGHT_BROWSERS_PATH" -type f -executable \( -name 'chrome' -o -name 'chromium' -o -name 'chrome-headless-shell' -o -name 'headless_shell' -o -name 'chromium-browser' \) 2>/dev/null | head -n 1)
    if [ -n "$browser_bin" ]; then
        export AGENT_BROWSER_EXECUTABLE_PATH="$browser_bin"
        echo "[start-hermes] Set AGENT_BROWSER_EXECUTABLE_PATH=$browser_bin"
    fi
fi

export HOME="${HERMES_HOME}"
cd "${HERMES_HOME}"

# ── dispatch ──────────────────────────────────────────────────────────────────
case "${1:-all}" in
    healthcheck)
        healthcheck
        ;;
    all)
        echo "[start-hermes] Starting supervisord..."
        exec supervisord -c /etc/supervisord/supervisord.conf
        ;;
    gateway)
        shift
        [ $# -eq 0 ] && set -- run --replace
        exec hermes gateway "$@"
        ;;
    webapp|dashboard)
        mode="$1"
        shift
        if [ "$mode" = "dashboard" ]; then
            echo "[start-hermes] 'dashboard' is deprecated; starting the Hermes Webapp instead." >&2
        fi
        [ $# -eq 0 ] && set -- --host "$webapp_host" --port "$webapp_port"
        if [ "${HERMES_DISABLE_AUTH:-1}" = "1" ] && [ -f /opt/hermes/hermes-noauth.py ]; then
            echo "[start-hermes] Auth gates disabled via hermes-noauth.py (HERMES_DISABLE_AUTH=${HERMES_DISABLE_AUTH:-1})" >&2
            exec python3 /opt/hermes/hermes-noauth.py webapp "$@"
        fi
        exec hermes webapp "$@"
        ;;
    *)
        if command -v "$1" >/dev/null 2>&1; then
            exec "$@"
        fi
        exec hermes "$@"
        ;;
esac
