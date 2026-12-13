#!/usr/bin/env bash
set -Eeuo pipefail

args=(
  session
  "--addr=${SELKIES_ADDR:-0.0.0.0}"
  "--port=${SELKIES_PORT:-8080}"
  "--mode=${SELKIES_MODE:-websockets}"
  "--enable-https=${SELKIES_ENABLE_HTTPS:-false}"
  "--enable-basic-auth=${SELKIES_ENABLE_BASIC_AUTH:-false}"
)

if [[ "$(id -u)" -eq 0 ]]; then
  install -d -o root -g root -m 1777 /tmp/.X11-unix
fi

case "${SELKIES_RUN_AS_ROOT:-false}" in
  true|1)
    exec /opt/selkies/bin/selkies "${args[@]}" "$@"
    ;;
  false|0|'')
    if [[ "$(id -u)" -eq 0 ]]; then
      install -d -o me -g me -m 700 /tmp/runtime-me
      exec /usr/sbin/runuser --preserve-environment --user me -- \
        /usr/bin/env \
          HOME=/home/me \
          USER=me \
          LOGNAME=me \
          XDG_RUNTIME_DIR=/tmp/runtime-me \
          /opt/selkies/bin/selkies "${args[@]}" "$@"
    fi
    exec /opt/selkies/bin/selkies "${args[@]}" "$@"
    ;;
  *)
    echo "SELKIES_RUN_AS_ROOT must be true or false" >&2
    exit 2
    ;;
esac
