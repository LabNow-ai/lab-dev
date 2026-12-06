# Distributed under the terms of the Modified BSD License.

ARG BASE_NAMESPACE
ARG BASE_IMG="node"
FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG}

LABEL maintainer="postmaster@labnow.ai"
# LABEL com.thiefling.ignis.obsidian-version="1.15.1"

ENV NODE_ENV=production \
    PORT=8080 \
    PUID=1000 \
    PGID=1000 \
    IGNIS_WORKSPACE_MODE=true
ENV VAULT_ROOT=/vaults
ENV IGNIS_OBSIDIAN_PIN=1.15.1
ENV OBSIDIAN_VERSION=$IGNIS_OBSIDIAN_PIN
ENV OBSIDIAN_ASSETS_PATH=/app/obsidian-app

WORKDIR /app

# Copy utility scripts
COPY work /opt/ignis/

RUN set -eux \
 && apt-get update && apt-get install -y --no-install-recommends ca-certificates curl gosu \
 ## Clone and build ignis from source
 && chmod +x /opt/ignis/*.sh \
 && git init \
 && git remote add origin https://github.com/Nystik-gh/ignis.git \
 && git fetch --depth 1 origin 5703ec8ac880e9910233fdbc5715ad7650ea1c2c \
 && git checkout --detach FETCH_HEAD \
 && test "$(git rev-parse HEAD)" = 5703ec8ac880e9910233fdbc5715ad7650ea1c2c \
 && git apply /opt/ignis/workspace.patch \
 ## Install build-time dependencies explicitly: NODE_ENV=production would otherwise omit esbuild.
 && npm install --include=dev --prefer-offline --no-audit --fetch-retries=5 \
 && IGNIS_BUILD=labnow npm run build \
 && chmod +x /app/apps/ignis-server/scripts/entrypoint.sh \
 && ln -sf /opt/ignis/start-ignis.sh /usr/local/bin/ignis-server \
 && rm /opt/ignis/workspace.patch \
 && npm cache clean --force \
 && source /opt/utils/script-utils.sh && install__clean

# Workspace data
VOLUME ["/srv/ignis"]

EXPOSE 8080

ENTRYPOINT ["tini", "-g", "--"]
CMD ["/opt/ignis/start-ignis.sh"]
