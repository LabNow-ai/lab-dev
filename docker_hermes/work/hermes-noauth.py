#!/usr/bin/env python3
"""Hermes launcher wrapper that disables Webapp authentication gates.

This file lives outside the Hermes package tree, so `hermes update` does not
touch it. It monkeypatches the auth predicates at startup instead of editing
`web_server.py`, which otherwise gets stashed by upstream update tooling.

Debug/internal use only. Anyone who can reach the Webapp port gets full access.
"""

import sys

# Each patched symbol returns "no auth gate / allow". Extra symbols are only
# relevant if a 403 shows up on WebSocket or the Files page.
PATCHES = {
    "should_require_auth": lambda *a, **k: False,
    "should_require_dashboard_auth": lambda *a, **k: False,
    "public_hosts_engage_gate": lambda *a, **k: False,
    "_local_dashboard_request": lambda *a, **k: True,
    "_ws_host_origin_is_allowed": lambda *a, **k: True,
    "_ws_client_is_allowed": lambda *a, **k: True,
    "_ws_request_is_allowed": lambda *a, **k: True,
}


def apply_patches() -> None:
    # Import the entry module first so all submodules are loaded and can be
    # patched, including copies created by `from x import y`.
    import hermes_cli.web_server  # noqa: F401

    hit = {name: [] for name in PATCHES}
    for mod_name, mod in list(sys.modules.items()):
        if mod is None or not mod_name.startswith("hermes_cli"):
            continue
        for attr, replacement in PATCHES.items():
            if hasattr(mod, attr):
                setattr(mod, attr, replacement)
                hit[attr].append(mod_name)

    for attr, mods in hit.items():
        print(f"[noauth-patch] {attr}: {mods or 'NOT FOUND'}", file=sys.stderr)

    if not hit["should_require_auth"]:
        sys.exit(
            "hermes-noauth: upstream renamed should_require_auth; "
            "re-check hermes_cli web_server symbols and update PATCHES"
        )


def main() -> None:
    apply_patches()
    from hermes_cli.main import main as hermes_main

    sys.exit(hermes_main())


if __name__ == "__main__":
    main()
