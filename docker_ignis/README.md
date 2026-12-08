# Ignis Server

`ignis` is a containerized Obsidian sync server based on the [Ignis](https://github.com/Nystik-gh/ignis) project. It enables self-hosted Obsidian vault synchronization.

---

## 1. Port Configuration

The Ignis container hosts services on the following port:
- **`8080` (HTTP)**: Web interface for vault management and synchronization.

### Key Environment Variables:
- `PORT`: Server port (defaults to `8080`).
- `PUID`: User ID for file ownership (defaults to `1000`).
- `PGID`: Group ID for file ownership (defaults to `1000`).
- `OBSIDIAN_VERSION`: Obsidian runtime version (defaults to the image's bundled `1.15.1`).
- `IGNIS_OBSIDIAN_PIN`: Docker build argument selecting the Obsidian version bundled in the image (defaults to `1.15.1`).
- `OBSIDIAN_HEADLESS_VERSION`: Docker build argument selecting the bundled `obsidian-headless` version (defaults to `0.0.14`).
- `IGNIS_WORKSPACE_ROOT`: Container path for the persistent workspace (defaults to `/srv/ignis`).
- `VAULT_ROOT` and `DATA_ROOT`: Paths for vaults and Ignis state; default to subdirectories of `IGNIS_WORKSPACE_ROOT`.
- `OBSIDIAN_ASSETS_PATH`: Path for the Obsidian application assets (defaults to `/opt/ignis/obsidian-app`).
- `IGNIS_WORKSPACE_MODE`: Defaults to `true`; requires a persistent mount at `IGNIS_WORKSPACE_ROOT`.

---

## 2. Data Persistence

Ignis stores persistent user data under `IGNIS_WORKSPACE_ROOT` (default `/srv/ignis`):

- **`$VAULT_ROOT`** (default `/srv/ignis/vaults`): Stores Obsidian vaults. Each subfolder represents a vault.
- **`$DATA_ROOT`** (default `/srv/ignis/data`): Stores Ignis state, server plugin settings, and sync configuration.
- **`$OBSIDIAN_ASSETS_PATH`** (default `/opt/ignis/obsidian-app`): Contains the Obsidian application assets bundled during image build.

### Important Notes:
- Mount a persistent volume or host directory at `IGNIS_WORKSPACE_ROOT`; workspace mode refuses to start without it.
- File ownership is controlled by `PUID` and `PGID` environment variables.
- Both the Obsidian application and `obsidian-headless` CLI are installed during image build, so startup does not need to fetch them. Set `IGNIS_OBSIDIAN_PIN` or `OBSIDIAN_HEADLESS_VERSION` at build time to select bundled versions; changing `OBSIDIAN_VERSION` at runtime can still trigger an Obsidian download. `obsidian-headless` is marked `UNLICENSED`; only redistribute images containing it if you have the required rights.

---

## 3. Local Startup

### Build Local Image

Always build the image using `tool.sh` from the repository root to ensure internal base image dependencies (`BASE_NAMESPACE=quay.io/labnow`) are resolved correctly:

```bash
export REGISTRY_SRC=quay.io
export REGISTRY_DST=quay.io
export CI_PROJECT_NAME=LabNow/lab-dev
source ./tool.sh
build_image_no_tag ignis local docker_ignis/ignis.Dockerfile
```

### Start with Docker Compose

1. Navigate to the demo directory:
   ```bash
   cd docker_ignis/demo
   ```

2. Launch the container:
   ```bash
   docker compose up -d
   ```

### Access Ignis

Visit `http://localhost:8080` to access the Ignis web interface.

---

## 4. Vault Management

### Add Vaults

Place your Obsidian vault folders inside `$VAULT_ROOT` (default `/srv/ignis/vaults`):
```
vaults/
├── MyVault/
│   ├── .obsidian/
│   └── notes/
└── AnotherVault/
    └── notes/
```

Ignis will automatically detect and load vaults on startup.

### Network Access

For LAN or internet access, configure TLS via a reverse proxy or set up authentication. See the official [Ignis documentation](https://ignis.thiefling.com/docs/server/deploy/) for details.

---

## 5. Docker Run Example

For one-off testing without Docker Compose:

```bash
docker run -d \
  --name svc-ignis \
  --hostname svc-ignis \
  -p 8080:8080 \
  -v ignis-data:/srv/ignis \
  -e PUID=1000 \
  -e PGID=1000 \
  quay.io/labnow/ignis:latest
```

---

## 6. References

- [Ignis GitHub Repository](https://github.com/Nystik-gh/ignis)
- [Official Deployment Guide](https://ignis.thiefling.com/docs/server/deploy/)
- [Environment Variables](https://ignis.thiefling.com/docs/server/environment/)
