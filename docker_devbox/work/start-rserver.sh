#! /usr/bin/env bash
[ $BASH ] && [ -f /etc/profile  ] && [ -z $ENTER_PROFILE ] && . /etc/profile

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

if [[ "$RSTUDIO_ARGS $@" != *"--www-port="* ]]; then
  RSTUDIO_ARGS="--www-port=8787 $RSTUDIO_ARGS"
fi
if [[ "$RSTUDIO_ARGS $@" != *"--www-root-path="* ]]; then
  WWW_ROOT_PATH=$(echo "${JUPYTERHUB_SERVICE_PREFIX%/}/rserver/" || echo "/rserver/")
  RSTUDIO_ARGS="--www-root-path $WWW_ROOT_PATH $RSTUDIO_ARGS"
fi

read -r -a SERVER_ARGS <<< "${RSTUDIO_ARGS:-}"
SERVER_ARGS+=("$@")
FILTERED_ARGS=()
SKIP_AUTH_NONE_VALUE=0
for arg in "${SERVER_ARGS[@]}"; do
  if (( SKIP_AUTH_NONE_VALUE )); then
    SKIP_AUTH_NONE_VALUE=0
    continue
  fi
  case "$arg" in
    --auth-none)
      SKIP_AUTH_NONE_VALUE=1
      ;;
    --auth-none=*)
      ;;
    *)
      FILTERED_ARGS+=("$arg")
      ;;
  esac
done
FILTERED_ARGS+=(--auth-none=1)

USER=root exec /opt/rstudio-server/bin/rserver "${FILTERED_ARGS[@]}"
