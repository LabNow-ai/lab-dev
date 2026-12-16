# OpenBao

`openbao` is a container image for [OpenBao](https://openbao.org/), an identity-based secrets and encryption management system. It downloads the latest stable OpenBao release at image build time.

The image follows the repository's internal base-image convention:

- `go-stack` is used for the release download stage.
- `atom` is used as the runtime stage.
- The release binary and its version are installed in the build stage.
- The binary is installed at `/opt/openbao/bao`, with `/usr/local/bin/bao` as a symlink.
- `/usr/local/bin/vault` is provided as a compatibility symlink.

## Ports and persistence

- **`8200/tcp`**: OpenBao API and UI.
- **`/opt/openbao/config`**: HCL or JSON configuration files.
- **`/opt/openbao/logs`**: Optional audit log output.
- **`/opt/openbao/data`**: Raft storage data for a persistent single-node or cluster deployment.

The default command starts an in-memory development server. Do not use the default development command in production.

## Build locally

Always build from the repository root with `tool.sh`, so the internal base images are resolved through `BASE_NAMESPACE`:

```bash
export REGISTRY_SRC=quay.io
export REGISTRY_DST=quay.io
export CI_PROJECT_NAME=LabNow/lab-dev
source ./tool.sh
build_image_no_tag openbao local docker_openbao/openbao.Dockerfile
```

The build selects the first non-prerelease GitHub release whose tag matches `vX.Y.Z`,
then downloads the matching Linux binary for the target architecture. This means
rebuilding the same image later can pick up a newer stable release. The UI still needs
to be enabled in the server configuration with `ui = true`.

## Debug with Docker Compose

After building the image, start the local development server with:

```bash
cp docker_openbao/compose/.env.example docker_openbao/compose/.env
docker compose --env-file docker_openbao/compose/.env \
  -f docker_openbao/compose/docker-compose.openbao.yml up -d
docker compose --env-file docker_openbao/compose/.env \
  -f docker_openbao/compose/docker-compose.openbao.yml logs -f openbao
```

The Compose stack binds port 8200 to localhost and starts OpenBao in development
mode with the root token from `OPENBAO_DEV_ROOT_TOKEN_ID`. This configuration is
for local debugging only.

## OIDC login for the Web UI

The server configuration example [`demo/openbao-oidc.hcl`](demo/openbao-oidc.hcl)
enables the embedded UI at `/ui/`, uses Raft storage, and enables TLS. It is a
template: replace the hostname and certificate paths before use.

The OIDC auth method and role are runtime configuration, so they cannot be
declared in the server HCL file. After starting OpenBao and authenticating with
an initial administrator token, configure them through the CLI/API:

```bash
export BAO_ADDR=https://openbao.example.com:8200
export BAO_TOKEN=<initial-admin-token>

bao auth enable -path=oidc jwt

bao write auth/oidc/config \
  oidc_discovery_url="https://idp.example.com/realms/example" \
  oidc_client_id="openbao" \
  oidc_client_secret="<oidc-client-secret>"

bao policy write openbao-admin docker_openbao/demo/openbao-admin-policy.hcl

bao write auth/oidc/role/admin -<<'EOF'
{
  "role_type": "oidc",
  "user_claim": "sub",
  "groups_claim": "groups",
  "oidc_scopes": ["openid", "profile", "email", "groups"],
  "bound_audiences": ["openbao"],
  "allowed_redirect_uris": [
    "https://openbao.example.com:8200/ui/vault/auth/oidc/oidc/callback"
  ],
  "policies": ["openbao-admin"],
  "ttl": "1h",
  "max_ttl": "8h"
}
EOF
```

Register the exact same redirect URI in the OIDC provider. Then open
`https://openbao.example.com:8200/ui/`, select **OIDC**, and enter the role name
`admin` if the UI asks for it. Restrict the role with `bound_claims` or a group
claim in production; the example administrator policy is intentionally broad
and is only a starting point.

## Run in development mode

```bash
docker run --rm -it \
  --name openbao-dev \
  --publish 8200:8200 \
  --env BAO_DEV_ROOT_TOKEN_ID=root \
  quay.io/labnow/openbao:local
```

For a persistent server, mount configuration and storage directories and provide a production configuration:

```bash
docker run -d \
  --name openbao \
  --publish 8200:8200 \
  --volume openbao-config:/opt/openbao/config \
  --volume openbao-data:/opt/openbao/data \
  --volume openbao-logs:/opt/openbao/logs \
  quay.io/labnow/openbao:local \
  server
```

Useful environment variables include:

- `BAO_DEV_ROOT_TOKEN_ID`: root token for development mode.
- `BAO_DEV_LISTEN_ADDRESS`: development listener, default `0.0.0.0:8200`.
- `BAO_LOCAL_CONFIG`: add JSON configuration through the environment before starting the server.
- `BAO_CONFIG_DIR`: configuration directory, default `/opt/openbao/config`.
