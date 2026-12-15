# Distributed under the terms of the Modified BSD License.

ARG BASE_NAMESPACE
ARG BASE_IMG_BUILD="node"
# prisma-python invokes Node again for migration operations, so node is required in runtime.
ARG BASE_IMG="node"

# Leave empty to resolve the latest LiteLLM release at build time.
ARG LITELLM_REF=""
ARG BUILD_DASHBOARD="true"

# --- Building Stage ---
FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG_BUILD} AS builder

ARG LITELLM_REF
ARG BUILD_DASHBOARD

LABEL maintainer="postmaster@labnow.ai"

WORKDIR /build

# Clone the fixed source and build its Python wheel.
# Dashboard export is optional: the API proxy does not depend on the browser dashboard.
RUN set -eux \
 && URL_LITELLM="https://github.com/BerriAI/litellm.git" \
 && VER_LITELLM="${LITELLM_REF}" \
 && if [ -z "${VER_LITELLM}" ]; then \
      VER_LITELLM="$(curl -fsSL "https://api.github.com/repos/BerriAI/litellm/releases/latest" | jq -r '.tag_name')"; \
    fi \
 && test -n "${VER_LITELLM}" \
 && echo "Checking out litellm ${VER_LITELLM} from: ${URL_LITELLM}" \
 && git init . && git remote add origin ${URL_LITELLM} \
 && git fetch --depth 1 origin "${VER_LITELLM}" \
 && git checkout --detach FETCH_HEAD \
 ## test "$(git rev-parse HEAD)" = "${LITELLM_REF}" \
 && if [ "${BUILD_DASHBOARD}" = "true" ]; then \
      cd litellm/ui/litellm-dashboard \
      && npm install && NODE_ENV=production npm run build \
      && mkdir -pv ../../proxy/_experimental \
      && cp -rf out ../../proxy/_experimental/; \
    fi \
 && cd /build \
 && python3 -m pip install --upgrade pip build \
 && python3 -m build --wheel --outdir dist

COPY work /build/dist

# --- Runtime Stage ---
FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG}

LABEL maintainer="postmaster@labnow.ai"

ENV HOME_LITELLM=/opt/litellm
ENV STORE_MODEL_IN_DB=true

WORKDIR ${HOME_LITELLM}

COPY --from=builder /build/dist/ /tmp/

RUN set -eux && mkdir -pv /opt/litellm \
 && mv /tmp/start-litellm.sh /opt/litellm && chmod +x /opt/litellm/*.sh \
 && ln -sf /opt/litellm/start-litellm.sh /usr/local/bin/start-litellm.sh \
 && mv /tmp/entrypoint/docker-entrypoint.sh /opt/litellm/ \
 && mv /tmp/entrypoint/docker-entrypoint.d /opt/litellm/ \
 && rm -rf /tmp/entrypoint \
 && chmod +x /opt/litellm/docker-entrypoint.sh /opt/litellm/docker-entrypoint.d/* \
 && WHEEL="$(find /tmp -maxdepth 1 -name '*.whl' -print -quit)" \
 && test -n "${WHEEL}" \
 && pip install --no-cache-dir "${WHEEL}[proxy]" "fastapi==0.136.3" "prisma>=0.11.0,<1.0" \
 && python3 -c 'from fastapi.dependencies.utils import get_flat_dependant; import prisma' \
 && PRISMA_SCHEMA=$(python3 -c 'import pathlib, litellm; print(pathlib.Path(litellm.__file__).parent / "proxy" / "schema.prisma")') \
 && test -f "${PRISMA_SCHEMA}" \
 ## Keep the generated query engine outside /root: install__clean removes
 ## root-owned caches, while the runtime starts with HOME=/opt/litellm.
 && PRISMA_HOME_DIR="${HOME_LITELLM}" prisma generate --schema "${PRISMA_SCHEMA}" \
 && test -d "${HOME_LITELLM}/.cache/prisma-python" \
 && source /opt/utils/script-utils.sh && install__clean \
 && LITELLM_LOCAL_MODEL_COST_MAP=True PRISMA_HOME_DIR="${HOME_LITELLM}" \
      python3 -c 'from prisma import Prisma; from litellm.proxy.db.prisma_engine import initialize_query_engine; initialize_query_engine(Prisma(use_dotenv=False))'

VOLUME /root/workspace
EXPOSE 4000

ENTRYPOINT ["tini", "-g", "--"]
SHELL ["/bin/bash", "--login", "-o", "pipefail", "-c"]
CMD ["/opt/litellm/docker-entrypoint.sh", "/bin/bash", "--login", "start-litellm.sh"]

HEALTHCHECK --interval=25s --timeout=5s --start-period=60s --retries=3 \
  CMD ["curl", "-fsSk", "http://127.0.0.1:4000/health/readiness"]
