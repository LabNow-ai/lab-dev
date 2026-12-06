#!/usr/bin/env bash
set -eu

if [ "$#" -eq 0 ] || [[ "$1" == -* ]]; then
  exec /opt/selkies/docker-entrypoint.sh "$@"
fi

exec "$@"
