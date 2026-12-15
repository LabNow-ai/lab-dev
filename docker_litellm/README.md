# LiteLLM Proxy

Deployment image and local baseline for the upstream [LiteLLM Proxy](https://github.com/BerriAI/litellm).

The image packages an unmodified LiteLLM release with the dashboard, a pre-generated Prisma query engine, and a secret-aware entrypoint. Compose provides PostgreSQL 18, Valkey 9, and single/HA proxy profiles.

## Image Highlights

- **Latest upstream by default**: resolves the latest GitHub release at build time. Set `LITELLM_REF` to a tag for reproducible builds.
- **Self-contained runtime**: builds the Python wheel from source, optionally bundles the LiteLLM dashboard (`BUILD_DASHBOARD=true`), pre-generates the Prisma client, and smoke-tests the query engine during the build.
- **HA-ready entrypoint**: hook scripts under `/opt/litellm/docker-entrypoint.d/` prepare secrets/configuration and run one advisory-lock-protected Prisma migration on the primary replica.
- **Secret-aware startup**: reads Docker secret files only inside the container entrypoint and builds `DATABASE_URL` at runtime.
- **Operational defaults**: `tini` as PID 1, port `4000`, `/health/readiness` healthcheck, and `start-litellm.sh` argument passthrough.

## Build

```bash
source ./tool.sh
build_image_no_tag litellm local docker_litellm/litellm.Dockerfile

# Reproducible build
build_image_no_tag litellm src-<sha12> docker_litellm/litellm.Dockerfile \
  --build-arg LITELLM_REF=v1.113.5

# API-only image without the dashboard
build_image_no_tag litellm local docker_litellm/litellm.Dockerfile \
  --build-arg BUILD_DASHBOARD=false
```

## Run with Compose

```bash
cd docker_litellm/compose
cp .env.example .env
# Fill LITELLM_MASTER_KEY, POSTGRES_PASSWORD, and REDIS_PASSWORD in .env.
docker compose --env-file .env -f docker-compose.litellm.yml --profile single up -d
```

- `--profile single`: starts `litellm-1` on `127.0.0.1:4000`.
- `--profile ha`: adds `litellm-2` on `127.0.0.1:4001`; it waits for `litellm-1` to migrate and become healthy.
- PostgreSQL and Valkey are internal-only; their data is bound to `/data/storage/database/postgres-18` and `/data/storage/database/valkey` (UID/GID `999:999`).
- `PROFILE_ENV` namespaces the Compose project, containers, and network. Use it to run parallel stacks; do not mix `-p` or `COMPOSE_PROJECT_NAME`.
- The bundled Compose file does not mount `compose/config.yaml`; add a bind mount to `/opt/litellm/config.yaml` if you want the reference configuration, otherwise the entrypoint creates a minimal config.

Stop the stack with:

```bash
docker compose --env-file .env -f docker-compose.litellm.yml --profile single down
```

## Standalone Testing Without PostgreSQL or Redis

For quick local testing, LiteLLM can be started as a single container without PostgreSQL or Redis. Use the bundled `config-standalone.yaml` (with `STORE_MODEL_IN_DB=false`) as the minimal config:

```bash
# Run from docker_litellm/compose.
LITELLM_MASTER_KEY="sk-litellm-test-change-me"

chmod +x ./obtain-lic.py
docker rm -f litellm-standalone >/dev/null 2>&1 || true

docker run -d \
  --pull=never \
  --name litellm-standalone \
  --hostname litellm-standalone \
  --restart unless-stopped \
  -p 127.0.0.1:4000:4000 \
  -e "LITELLM_MASTER_KEY=${LITELLM_MASTER_KEY}" \
  -e STORE_MODEL_IN_DB=false \
  -e LITELLM_LOG=INFO \
  -v "$(pwd)/config-standalone.yaml:/opt/litellm/config.yaml:ro" \
  quay.io/labnow/litellm:latest
```

Verify the proxy:

```bash
curl http://127.0.0.1:4000/health/readiness
curl -H "Authorization: Bearer ${LITELLM_MASTER_KEY}" http://127.0.0.1:4000/v1/models
curl -H "Authorization: Bearer ${LITELLM_MASTER_KEY}" http://127.0.0.1:4000/health/license
```

Notes:

- Replace `sk-litellm-test-change-me` with your own test key.
- `-p 127.0.0.1:4000:4000` binds port `4000` to localhost only. Use `-p 4000:4000` to expose it on all interfaces.
- `--pull=never` uses the already-pulled local image; omit it if Docker should pull the image automatically.
- To add models, edit `docker_litellm/compose/config-standalone.yaml` and run `docker restart litellm-standalone`.
- Stop and remove the test container with `docker rm -f litellm-standalone`.

### License Injection

`obtain-lic.py` is executed as an executable `.py` hook before LiteLLM starts. It obtains LiteLLM licence and stores it at `/run/secrets/litellm_license`. And then `config-standalone.yaml` reads the file into the LiteLLM process environment:

```yaml
environment_variables:
  LITELLM_LICENSE: os.environ/oidc/file//run/secrets/litellm_license
```

`os.environ/...` triggers LiteLLM's secret resolver, and `oidc/file//...` reads the absolute file path from the default allowed secret directory `/run/secrets`. LiteLLM then verifies the license locally against the generated `public_key.pem`. If the hook writes to another path, either place it under `/run/secrets` or extend `LITELLM_OIDC_ALLOWED_CREDENTIAL_DIRS`. The same pattern works for any generated `KEY=VALUE` secret: write the value to a file and map it under `environment_variables`.

## Startup Contract

`/opt/litellm/docker-entrypoint.sh` runs executable files in `/opt/litellm/docker-entrypoint.d/` in sorted order:

| Hook | Purpose |
| --- | --- |
| `*.envsh` | Sourced in the entrypoint shell so exports reach the final process. |
| `*.sh`, `*.py` | Executed directly. |
| `10-setup-env.envsh` | Sets `HOME`/`PRISMA_HOME_DIR=/opt/litellm`, loads `*_FILE` secrets, builds `DATABASE_URL`, and defaults `STORE_PROMPTS_IN_SPEND_LOGS=false`. |
| `20-default-config.sh` | Creates a minimal `config.yaml` only when none is mounted. |
| `run-migration-locked.py` | With `LITELLM_RUN_BOOTSTRAP_MIGRATION=true`, acquires a PostgreSQL advisory lock and runs LiteLLM migrations before the proxy starts. |
| `obtain-lic.py` (standalone mount) | Generates the test key pair and license, then writes the license file consumed by `config-standalone.yaml`. |

The default command starts `/opt/litellm/start-litellm.sh`, which runs `litellm --config config.yaml --port 4000 --host 0.0.0.0`. Extra arguments passed to the image are executed directly when the first argument is a command, otherwise they are forwarded to `litellm`.

## Configuration

| Variable | Default / Required | Notes |
| --- | --- | --- |
| `LITELLM_MASTER_KEY` / `LITELLM_MASTER_KEY_FILE` | Required | Management API key. |
| `POSTGRES_USER`, `POSTGRES_DB`, `POSTGRES_HOST`, `POSTGRES_PORT` | Required / `litellm`, `postgres`, `5432` | Used to construct `DATABASE_URL` when `POSTGRES_PASSWORD_FILE` is set. |
| `POSTGRES_PASSWORD` / `POSTGRES_PASSWORD_FILE` | Required | PostgreSQL password. |
| `REDIS_HOST`, `REDIS_PORT`, `REDIS_PASSWORD` / `REDIS_PASSWORD_FILE` | Required | Shared Valkey/Redis cache and coordination. |
| `LITELLM_RUN_BOOTSTRAP_MIGRATION` | `false` | Set to `true` on the primary replica only. |
| `LITELLM_DISABLE_PRISMA_SCHEMA_UPDATE` | Forced `true` | Entrypoint blocks migrations in proxy processes; bootstrap unlocks it for its child. |
| `STORE_PROMPTS_IN_SPEND_LOGS` | `false` | Keeps metering while avoiding prompt/completion content in SpendLogs. |
| `LITELLM_PORT`, `LITELLM_HOST` | `4000`, `0.0.0.0` | Proxy listen address. |
| `REDIS_CIRCUIT_BREAKER_RECOVERY_TIMEOUT` | `5` | Seconds before LiteLLM re-probes Redis after an outage. |
| `MIGRATION_LOCK_HOLD_SECONDS` | `0` | Test-only delay while holding the migration lock. |

`config.yaml` is read from `/opt/litellm/config.yaml`; if absent, the entrypoint creates a minimal file with an empty `model_list`. `compose/config.yaml` is a ready-to-mount reference that enables PostgreSQL-backed models, Redis auth caching, and content redaction; mount it or provide your own config, then add models through the management API or `model_list`. When running standalone with database-backed features, mount a config and provide either `DATABASE_URL` directly or `POSTGRES_PASSWORD_FILE` plus the `POSTGRES_*` variables; see [Standalone Testing Without PostgreSQL or Redis](#standalone-testing-without-postgresql-or-redis) for a DB-less test setup.

## Pitfalls to Watch

- **Not reproducible unless pinned**: empty `LITELLM_REF` means every build tracks the latest upstream release, so upstream behavior may change between builds.
- **Prisma is not in the `[proxy]` extra**: the image installs `prisma>=0.11.0,<1.0` explicitly and generates the client at build time. Keep Node in the runtime image and `PRISMA_HOME_DIR=/opt/litellm`; otherwise migration/query-engine startup fails.
- **Secrets remain in the final process**: Compose avoids secrets in container metadata, argv, and logs, but LiteLLM still requires `LITELLM_MASTER_KEY` and `DATABASE_URL` in its process environment. Treat host/Docker daemon access as privileged.
- **Redis is not part of readiness**: `/health/readiness` checks LiteLLM and PostgreSQL only. Redis outages break shared auth cache, rate limiting, and multi-replica coordination; probe Redis separately. Revoked key cache entries expire within `user_api_key_cache_ttl: 1` second.
- **Run migration once**: only `litellm-1`/the primary should set `LITELLM_RUN_BOOTSTRAP_MIGRATION=true`. The advisory lock prevents concurrent migrations, but not misconfiguration; secondary replicas must wait for the primary to become healthy.
- **SpendLogs retention is disabled by default**: if enabling `maximum_spend_logs_retention_period` in `general_settings`, keep at least 7 days and verify downstream ingestion watermarks and aggregates before cleanup. `LiteLLM_SpendLogs` is the metering source of truth.
- **Entrypoint hooks need execute permission**: `.envsh`, `.sh`, and `.py` files without `+x` are ignored. `.envsh` files are sourced; other scripts run as child processes.
- **Healthcheck scope**: the default healthcheck only proves the local LiteLLM process can reach PostgreSQL; it does not validate upstream model credentials or Redis.
- **Use scoped data-plane keys**: reserve `LITELLM_MASTER_KEY` for management endpoints and issue short-lived virtual keys with model, TTL, budget, and rate limits.
