# Ignis Server

`ignis` is a containerized Obsidian sync server based on the [Ignis](https://github.com/Nystik-gh/ignis) project. It enables self-hosted Obsidian vault synchronization.

---

## 1. Port Configuration

The Ignis container hosts services on the following port:
- **`8080` (HTTP)**: Web interface for vault management and synchronization.

### Key Environment Variables:
- `OB_PORT`: Server port (defaults to `8080`).
- `PUID` and `PGID`: User and group IDs for file ownership (default to `1000`).
- `TZ`: Container timezone (defaults to `Asia/Shanghai`).
- `OB_VERSION`: Obsidian runtime version (defaults to the image's bundled `1.15.1`).
- `OB_OBSIDIAN_PIN`: Docker build argument selecting the bundled Obsidian version (defaults to `1.15.1`).
- `OB_HEADLESS_VERSION`: Docker build argument selecting the bundled `obsidian-headless` version (defaults to `0.0.14`).
- `OB_WORKSPACE_ROOT`: Container path for persistent Ignis state (defaults to `/srv/ignis`).
- `OB_VAULT_ROOT`: Obsidian vault directory (defaults to `/root/workspaces/obsidian`).
- `OB_DATA_ROOT`: Ignis state directory (defaults to `/srv/ignis/data`).
- `OB_ASSETS_PATH`: Path for Obsidian application assets (defaults to `/opt/ignis/obsidian-app`).

---

## 2. Data Persistence

Ignis stores persistent state and vaults in separate configurable directories:

- **`$OB_VAULT_ROOT`** (default `/root/workspaces/obsidian`): Stores Obsidian vaults. Each subfolder represents a vault.
- **`$OB_DATA_ROOT`** (default `/srv/ignis/data`): Stores Ignis state, server plugin settings, and sync configuration.
- **`$OB_ASSETS_PATH`** (default `/opt/ignis/obsidian-app`): Contains the Obsidian application assets bundled during image build.

### Important Notes:
- The directories are created at startup; a persistent mount is optional. In Compose, `OB_VAULT_DIR` and `OB_DATA_DIR` bind-mount host directories for persistence.
- File ownership is controlled by `PUID` and `PGID`.
- Both the Obsidian application and `obsidian-headless` CLI are installed during image build, so startup does not need to fetch them. Set `OB_OBSIDIAN_PIN` or `OB_HEADLESS_VERSION` at build time to select bundled versions; changing `OB_VERSION` at runtime can still trigger an Obsidian download. `obsidian-headless` is marked `UNLICENSED`; only redistribute images containing it if you have the required rights.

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

Place your Obsidian vault folders inside `$OB_VAULT_ROOT` (default `/root/workspaces/obsidian`):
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
  -v ignis-vaults:/root/workspaces/obsidian \
  -e PUID=1000 \
  -e PGID=1000 \
  quay.io/labnow/ignis:latest
```

---

## 6. References

- [Ignis GitHub Repository](https://github.com/Nystik-gh/ignis)
- [Official Deployment Guide](https://ignis.thiefling.com/docs/server/deploy/)
- [Environment Variables](https://ignis.thiefling.com/docs/server/environment/)
