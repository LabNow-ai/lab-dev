#!/bin/sh
set -eu

chrome_bin=${CHROME_BIN:-/opt/google/chrome/chrome}

case "${CHROME_NO_SANDBOX:-false}" in
  true|1) set -- --no-sandbox "$@" ;;
  false|0|'') ;;
  *)
    echo "CHROME_NO_SANDBOX must be true or false" >&2
    exit 2
    ;;
esac

if [ ! -x "${chrome_bin}" ]; then
  echo "Chrome executable not found or not executable: ${chrome_bin}" >&2
  exit 127
fi

if [ "$(id -u)" -ne 0 ]; then
  if [ "$(id -u)" -eq 1001 ]; then
    exec "${chrome_bin}" "$@"
  fi
  echo "x-www-browser must run as root or UID 1001 (me)" >&2
  exit 1
fi

xhost +SI:localuser:me >/dev/null
install -d -o me -g me -m 700 /tmp/runtime-me

exec /usr/sbin/runuser --preserve-environment --user me -- \
  /usr/bin/env -u XAUTHORITY \
    HOME=/home/me \
    USER=me \
    LOGNAME=me \
    XDG_RUNTIME_DIR=/tmp/runtime-me \
    "${chrome_bin}" "$@"
