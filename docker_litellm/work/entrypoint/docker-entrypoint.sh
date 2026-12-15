#!/bin/sh
# vim:sw=4:ts=4:et

set -e

entrypoint_log() {
    if [ -z "${LITELLM_ENTRYPOINT_QUIET_LOGS:-}" ]; then
        echo "$@"
    fi
}

if /usr/bin/find "/opt/litellm/docker-entrypoint.d/" -mindepth 1 -maxdepth 1 -type f -print -quit 2>/dev/null | read v; then
    entrypoint_log "$0: /opt/litellm/docker-entrypoint.d/ is not empty, will attempt to perform configuration"

    entrypoint_log "$0: Looking for startup scripts in /opt/litellm/docker-entrypoint.d/"
    # Read the script list from a file (not a pipeline) so .envsh exports
    # remain in this shell and reach the final exec "$@" below.
    script_list="$(mktemp)"
    trap 'rm -f "$script_list"' EXIT
    /usr/bin/find "/opt/litellm/docker-entrypoint.d/" -follow -type f -print | sort -V > "$script_list"
    while IFS= read -r f; do
        case "$f" in
            *.envsh)
                if [ -x "$f" ]; then
                    entrypoint_log "$0: Sourcing $f";
                    . "$f"
                else
                    # warn on shell scripts without exec bit
                    entrypoint_log "$0: Ignoring $f, not executable";
                fi
                ;;
            *.sh)
                if [ -x "$f" ]; then
                    entrypoint_log "$0: Launching $f";
                    "$f"
                else
                    # warn on shell scripts without exec bit
                    entrypoint_log "$0: Ignoring $f, not executable";
                fi
                ;;
            *.py)
                if [ -x "$f" ]; then
                    entrypoint_log "$0: Launching $f";
                    python3 "$f"
                else
                    # warn on python scripts without exec bit
                    entrypoint_log "$0: Ignoring $f, not executable";
                fi
                ;;
            *) entrypoint_log "$0: Ignoring $f";;
        esac
    done < "$script_list"
    rm -f "$script_list"

    entrypoint_log "$0: Configuration complete; ready for start up"
else
    entrypoint_log "$0: No files found in /opt/litellm/docker-entrypoint.d/, skipping configuration"
fi

exec "$@"
