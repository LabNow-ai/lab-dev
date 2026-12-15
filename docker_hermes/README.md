# Hermes Agent

This directory builds and runs a container image for [Hermes Agent](https://github.com/NousResearch/hermes-agent). The image is built from the upstream repository's `main` branch by default and includes its Python runtime, locked Python dependencies, Webapp and TUI frontends, and browser tooling.

## Ports and environment

The container exposes the Hermes Webapp on port `9119`. The legacy Hermes Dashboard is deprecated; use the gateway's Webapp (`hermes webapp`) or Hermes Desktop instead.

| Variable | Purpose | Default |
|---|---|---|
| `HERMES_WEBAPP_HOST` | Webapp bind address | `0.0.0.0` |
| `HERMES_WEBAPP_PORT` | Webapp port | `9119` |
| `HERMES_DISABLE_AUTH` | Launch Webapp through `hermes-noauth.py` to disable auth gates (including for `0.0.0.0` binds). Set to `0` to use stock upstream auth | `1` |

`start-hermes.sh dashboard` remains as a compatibility alias and starts `hermes webapp`. Existing `HERMES_DASHBOARD_HOST` and `HERMES_DASHBOARD_PORT` values are accepted as fallbacks; legacy Dashboard authentication settings are not used by the Webapp.

`hermes-noauth.py` is a startup wrapper kept outside the Hermes package tree (so upstream `hermes update` does not overwrite or stash it). It monkeypatches `should_require_auth`, `should_require_dashboard_auth`, `public_hosts_engage_gate`, and the local/WebSocket allow checks before invoking `hermes_cli.main`. Because it disables authentication, anyone who can reach port `9119` has full Webapp access: only publish the port on trusted networks, or set `HERMES_DISABLE_AUTH=0` and use upstream authentication or a reverse proxy.

## Persistent data

Mount a writable host directory at `/root/.hermes`. Hermes stores its configuration, credentials, sessions, memories, skills, and plans there. The Compose example mounts `HERMES_DATA_DIR` to this location.

## Build the image

Run the build helper from the repository root so the internal `node` base image is resolved correctly:

```bash
source ./tool.sh
build_image_no_tag hermes local docker_hermes/hermes.Dockerfile
```

This produces `quay.io/labnow/hermes:local`; it does not push the image. The Dockerfile checks out upstream `main` by default. It requires Python 3.14, installs the selected runtime extras and `uvicorn[standard]`, and builds the Webapp and TUI frontends during the image build.

For a reproducible build, pass a full upstream commit SHA and use a tag that identifies it:

```bash
build_image_no_tag hermes src-<12-hex-sha> docker_hermes/hermes.Dockerfile \
  --build-arg HERMES_SOURCE_REPOSITORY=https://github.com/NousResearch/hermes-agent.git \
  --build-arg HERMES_SOURCE_COMMIT=<40-hex-commit>
```

The resolved commit and source URL are recorded under `/opt/hermes/.labnow-source-*` in the image. A moving branch such as `main` tracks upstream changes and is not itself a reproducible source reference.

The Webapp uses the prebuilt frontends from the image and does not need a separate build step at container startup. The image uses the same internal Node.js base in both build and runtime stages, so Node is available for embedded chat sessions.

## Run with Docker Compose

1. Create a local environment file:

   ```bash
   cp docker_hermes/compose/.env.example docker_hermes/compose/.env
   ```

2. Set `HERMES_IMAGE=quay.io/labnow/hermes:local` and the desired model-provider credentials in that file.

3. Start the service:

   ```bash
   docker compose --env-file docker_hermes/compose/.env \
     -f docker_hermes/compose/docker-compose.hermes.yml up -d
   ```

The Compose service uses the local image name configured in `.env`. Its Webapp is published on port `9119` by default.

## Container modes

`start-hermes.sh` supports the following modes; the image defaults to `all`:

- `gateway`: Run the Hermes Gateway in the foreground.
- `webapp`: Run `hermes webapp` in the foreground.
- `dashboard`: Compatibility alias for `webapp`.
- `all`: Run the Gateway and Webapp under Supervisor.

If upgrading existing gateway configuration, review the migration preview suggested by Hermes:

```bash
hermes gateway migrate --backends --apply --dry-run
```

Open `http://localhost:9119` to access the Webapp. Configure at least one supported model provider in `docker_hermes/compose/.env`, for example:

```dotenv
OPENAI_API_KEY=your-key
OPENAI_BASE_URL=https://api.openai.com/v1
```

Do not commit API keys or other credentials.

## Run without Compose

```bash
docker run -d \
  --pull=never \
  --name svc-hermes \
  --hostname svc-hermes \
  -p 9119:9119 \
  -v /path/to/your/data:/root/.hermes \
  quay.io/labnow/hermes:local
```
