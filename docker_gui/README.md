# GUI Linux

This image runs a Linux GUI session and Google Chrome in a container, and streams the session to a browser using the latest stable Selkies release. Selkies Basic Auth is disabled by default; configure authentication at an upstream gateway, reverse proxy, or platform layer.

## Build

```bash
docker build --build-arg BASE_NAMESPACE=quay.io/labnow \
  -f docker_gui/gui_linux.Dockerfile -t labnow/gui:selkies docker_gui
```

The build downloads the latest stable Selkies GNU bundle and verifies it against the release's `SHA256SUMS` for the target architecture. The bundle is installed under `/opt/selkies` and includes the Selkies server, Xvfb/X11 session components, and `selkies-desktop`. `selkies-wm` is built into the Selkies server, not a separately launched system window manager. `selkies session` manages Xvfb, the session, and audio. The image uses X11, the built-in window manager, and Selkies desktop by default; it does not install or start Openbox, XFCE, labwc, or Weston.

The image includes Google Chrome, a regular `me` user (UID/GID `1001`), and an `/usr/local/bin/x-www-browser` launcher. Selkies and Chrome run as `me` by default. Set `SELKIES_RUN_AS_ROOT=true` only when Selkies must run as root; Chrome continues to run as `me`. The Chrome sandbox remains enabled by default. If the container runtime blocks Chrome's namespace sandbox, set `CHROME_NO_SANDBOX=true` to launch Chrome with `--no-sandbox`. This disables browser sandboxing; use it only for trusted workloads in an appropriately isolated container.

## Run

```bash
docker run --rm -p 8080:8080 labnow/gui:selkies
```

Open <http://localhost:8080> in a browser.

Authentication is not required by default. To enable Selkies Basic Auth:

```bash
docker run --rm -p 8080:8080 \
  -e SELKIES_ENABLE_BASIC_AUTH=true \
  -e SELKIES_BASIC_AUTH_USER=user \
  -e SELKIES_BASIC_AUTH_PASSWORD=mypasswd \
  labnow/gui:selkies
```

## Environment variables

| Variable | Default | Description |
| --- | --- | --- |
| `SELKIES_ADDR` | `0.0.0.0` | HTTP/WebSocket listen address. |
| `SELKIES_PORT` | `8080` | HTTP/WebSocket listen port. |
| `SELKIES_RUN_AS_ROOT` | `false` | Run Selkies as root instead of UID/GID `1001` (`me`). |
| `SELKIES_ENABLE_BASIC_AUTH` | `false` | Enable Selkies Basic Auth. |
| `SELKIES_BASIC_AUTH_USER` | empty | Basic Auth username. |
| `SELKIES_BASIC_AUTH_PASSWORD` | empty | Basic Auth password. |
| `SELKIES_WAYLAND` | `false` | Enable the Wayland backend. The image uses the bundle's Xvfb/X11 by default. |
| `SELKIES_WM` | `true` | Enable Selkies' built-in window manager. |
| `SELKIES_DESKTOP` | `true` | Start the `selkies-desktop` shell. Set to `false` to disable it. |
| `SELKIES_MODE` | `websockets` | Transport mode. Set to `webrtc` to use WebRTC/ICE. |
| `SELKIES_ENCODER` | `h264enc` | Video encoder. |
| `SELKIES_ENABLE_RESIZE` | `false` | Allow the browser window to control display resolution. |
| `SELKIES_STUN_HOST` | `stun.l.google.com` | STUN server hostname. |
| `SELKIES_STUN_PORT` | `19302` | STUN server port. |
| `SELKIES_TURN_HOST` | empty | TURN server hostname. Often required with Docker bridge networking, NAT, or proxies. |
| `SELKIES_TURN_PORT` | `3478` | TURN server port. |
| `SELKIES_TURN_PROTOCOL` | `udp` | TURN transport protocol. |
| `SELKIES_TURN_TLS` | `false` | Enable TLS for TURN. |
| `SELKIES_TURN_USERNAME` | empty | TURN username. |
| `SELKIES_TURN_PASSWORD` | empty | TURN password. |
| `SELKIES_TURN_SHARED_SECRET` | empty | Shared secret for HMAC-based TURN credentials. |

Selkies server arguments can also be passed directly:

```bash
docker run --rm -p 8080:8080 labnow/gui:selkies --encoder=vp8enc --enable-resize=true
```

## Transport and networking

The default `SELKIES_MODE=websockets` sends session data over HTTP/WebSocket and does not require WebRTC ICE or a TURN server.

To use WebRTC, set `SELKIES_MODE=webrtc`. Port `8080` serves the web UI and signaling WebSocket; video, audio, and input are sent over WebRTC using ICE-negotiated UDP/TCP candidates. STUN/TURN configuration and candidate reachability matter only in this mode.

WebRTC deployments using Docker bridge networking, cross-host access, NAT, reverse proxies, or HTTP-only exposure often require an external TURN server. Without TURN, expose the required WebRTC UDP/TCP port range and ensure the browser can route to the advertised candidates. If the page reports `Connection failed`, check ICE, TURN, and candidate reachability.

Example using an external TURN server:

```bash
docker run --rm -p 8080:8080 \
  -e SELKIES_MODE=webrtc \
  -e SELKIES_TURN_PROTOCOL=tcp \
  -e SELKIES_TURN_TLS=true \
  -e SELKIES_TURN_HOST=turn.example.com \
  -e SELKIES_TURN_PORT=443 \
  -e SELKIES_TURN_USERNAME="$TURN_USERNAME" \
  -e SELKIES_TURN_PASSWORD="$TURN_PASSWORD" \
  labnow/gui:selkies
```

The log message `Listening on http://0.0.0.0:8080` indicates that the HTTP server is ready. In WebRTC mode, repeated session setup, ICE candidate exchange, or peer cleanup messages usually indicate a TURN or candidate reachability issue.
