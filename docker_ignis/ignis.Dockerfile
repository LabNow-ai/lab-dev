# Distributed under the terms of the Modified BSD License.

ARG BASE_NAMESPACE
ARG BASE_IMG="node"
FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG}

LABEL maintainer="postmaster@labnow.ai"
# LABEL com.thiefling.ignis.obsidian-version="1.15.1"

ARG IGNIS_OBSIDIAN_PIN=1.15.1
ARG OBSIDIAN_HEADLESS_VERSION=0.0.14

ENV NODE_ENV=production \
    PORT=8080 \
    PUID=1000 \
    PGID=1000 \
    IGNIS_WORKSPACE_MODE=true
ENV IGNIS_WORKSPACE_ROOT=/srv/ignis \
    IGNIS_OBSIDIAN_PIN=${IGNIS_OBSIDIAN_PIN}
ENV OBSIDIAN_VERSION=$IGNIS_OBSIDIAN_PIN
ENV OBSIDIAN_ASSETS_PATH=/opt/ignis/obsidian-app

WORKDIR /opt/ignis

# Keep build helpers outside /opt; the runtime application and launcher share /opt/ignis.
COPY work/start-ignis.sh /tmp/start-ignis.sh
COPY work/workspace.patch /tmp/workspace.patch

RUN set -eux \
 && apt-get update && apt-get install -y --no-install-recommends ca-certificates curl gosu \
 ## Clone and build ignis from source
 && chmod +x /tmp/start-ignis.sh \
 && git init \
 && git remote add origin https://github.com/Nystik-gh/ignis.git \
 && git fetch --depth 1 origin main \
 && git checkout --detach FETCH_HEAD \
 && git apply /tmp/workspace.patch \
 ## Install build-time dependencies explicitly: NODE_ENV=production would otherwise omit esbuild.
 && npm install --include=dev --prefer-offline --no-audit --fetch-retries=5 \
 && IGNIS_BUILD=labnow npm run build \
 && chmod +x /opt/ignis/apps/ignis-server/scripts/entrypoint.sh \
 ## Bundle the pinned Obsidian application so containers do not download it on first startup.
 && mkdir -p "$OBSIDIAN_ASSETS_PATH" \
 && curl -fSL "https://github.com/obsidianmd/obsidian-releases/releases/download/v${IGNIS_OBSIDIAN_PIN}/obsidian-${IGNIS_OBSIDIAN_PIN}.asar.gz" -o /tmp/obsidian.asar.gz \
 && gunzip /tmp/obsidian.asar.gz \
 && ./node_modules/.bin/asar extract /tmp/obsidian.asar "$OBSIDIAN_ASSETS_PATH" \
 && test -f "$OBSIDIAN_ASSETS_PATH/index.html" \
 && printf '%s\n' "$IGNIS_OBSIDIAN_PIN" > "$OBSIDIAN_ASSETS_PATH/.obsidian-version" \
 && rm /tmp/obsidian.asar \
 ## Bundle obsidian-headless for air-gapped runtime environments.
 && npm install --global --prefix /usr/local --no-audit --no-fund "obsidian-headless@${OBSIDIAN_HEADLESS_VERSION}" \
 && command -v ob \
 && ob --version \
 && mv /tmp/start-ignis.sh /opt/ignis/start-ignis.sh \
 && ln -sf /opt/ignis/start-ignis.sh /usr/local/bin/ignis-server \
 && rm /tmp/workspace.patch \
 && npm cache clean --force \
 && source /opt/utils/script-utils.sh && install__clean

EXPOSE 8080

ENTRYPOINT ["tini", "-g", "--"]
CMD ["/opt/ignis/start-ignis.sh"]
