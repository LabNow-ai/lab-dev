#!/usr/bin/env python3
"""Hermes launcher wrapper that disables Webapp authentication gates.

Debug/internal use only: anyone who can reach the Webapp port gets full access.
"""

import sys

# Each patched symbol returns "no auth gate / allow". Extra symbols are only
# relevant if a 403 shows up on WebSocket or the Files page.
PATCHES = {
    **{n: (lambda *a, **k: False) for n in (
        "should_require_auth", "should_require_dashboard_auth", "public_hosts_engage_gate")},
    **{n: (lambda *a, **k: True) for n in (
        "_local_dashboard_request", "_ws_host_origin_is_allowed",
        "_ws_client_is_allowed", "_ws_request_is_allowed")},
}
MODULE_PREFIXES = ("hermes_cli", "gateway", "tui_gateway")


def _patch_remote_webapp_access() -> None:
    """Adapt the no-auth Webapp to forwarded ports (Codespaces, Docker publishing, proxies)."""
    import base64
    import hashlib
    from dataclasses import replace

    from gateway import run_api, webapp_listener
    from hermes_cli import web_server_dashboard, web_server_surface
    from hermes_cli.web_routers import webapp as webapp_routes

    if (policy := web_server_surface.POLICIES.get("webapp")) is not None:
        web_server_surface.POLICIES["webapp"] = replace(policy, html_token=True)

    bind_state = run_api.GatewayDashboardMount._bind_state

    def bind_state_noauth(self, web) -> None:
        bind_state(self, web)
        web.app.state.withhold_session_token = False

    run_api.GatewayDashboardMount._bind_state = bind_state_noauth
    webapp_listener._one_use_links_work = lambda *a, **k: False
    webapp_routes._http_origin = lambda v: (
        ("noauth", "noauth", 0) if isinstance(v, str) and v.startswith(("http://", "https://")) else None
    )

    # The Webapp reads its credential from sessionStorage, not __HERMES_SESSION_TOKEN__.
    # Seed that key in index.html so a direct visit works without a launch link.
    body = (
        "try{sessionStorage.setItem('hermes.webapp.session.v1:'+"
        "JSON.stringify([location.origin,window.__HERMES_BASE_PATH__||'']),"
        "window.__HERMES_SESSION_TOKEN__)}catch(e){}"
    )
    digest = base64.b64encode(hashlib.sha256(body.encode()).digest()).decode()
    html_response = web_server_dashboard.HTMLResponse

    def html_response_webapp_session(content, *args, **kwargs):
        if (isinstance(content, str)
                and "window.__HERMES_SESSION_TOKEN__=" in content
                and 'window.__HERMES_UI_SURFACE__="webapp"' in content):
            content = content.replace("</head>", f"<script>{body}</script></head>", 1)
            kwargs["headers"] = {
                key: value.replace("script-src ", f"script-src 'sha256-{digest}' ", 1)
                if key.lower() == "content-security-policy" else value
                for key, value in (kwargs.get("headers") or {}).items()
            }
        return html_response(content, *args, **kwargs)

    web_server_dashboard.HTMLResponse = html_response_webapp_session
    print("[noauth-patch] remote webapp access: session seeded, unchecked tickets, proxy-tolerant",
          file=sys.stderr)


def apply_patches() -> None:
    # Import the entry module first so submodules exist before scanning.
    import hermes_cli.web_server  # noqa: F401

    found = {}
    for name, replacement in PATCHES.items():
        mods = [
            mod_name for mod_name, mod in list(sys.modules.items())
            if mod is not None and mod_name.startswith(MODULE_PREFIXES) and hasattr(mod, name)
        ]
        for mod_name in mods:
            setattr(sys.modules[mod_name], name, replacement)
        found[name] = mods

    for name, mods in found.items():
        print(f"[noauth-patch] {name}: {mods or 'NOT FOUND'}", file=sys.stderr)
    if not found["should_require_auth"]:
        sys.exit("hermes-noauth: upstream renamed should_require_auth; update PATCHES")

    _patch_remote_webapp_access()


if __name__ == "__main__":
    apply_patches()
    from hermes_cli.main import main as hermes_main

    sys.exit(hermes_main())
