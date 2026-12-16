# Distributed under the terms of the Modified BSD License.

ARG BASE_NAMESPACE
ARG BASE_IMG_BUILD="go-stack"
ARG BASE_IMG="atom"
ARG OPENBAO_SOURCE_REPOSITORY="https://github.com/openbao/openbao.git"


# Stage 1: download the latest stable OpenBao release.
FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG_BUILD} AS builder
ARG TARGETARCH

COPY work/script-setup-openbao.sh /opt/utils/script-setup-openbao.sh
COPY work/docker-entrypoint.sh /opt/openbao/docker-entrypoint.sh
RUN set -eux \
 && source /opt/utils/script-setup-openbao.sh \
 && setup_openbao \
 && mkdir -pv /opt/openbao/config /opt/openbao/logs /opt/openbao/data \
 && chmod +x /opt/openbao/docker-entrypoint.sh


# Stage 2: runtime image.
FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG}
ARG OPENBAO_SOURCE_REPOSITORY

LABEL maintainer="postmaster@labnow.ai" \
      org.opencontainers.image.title="OpenBao" \
      org.opencontainers.image.description="OpenBao secrets and encryption management service" \
      org.opencontainers.image.source="${OPENBAO_SOURCE_REPOSITORY}"

COPY --from=builder /opt/openbao /opt/openbao

RUN set -eux \
 && ln -sf /opt/openbao/bao /usr/local/bin/bao \
 && ln -sf /opt/openbao/bao /usr/local/bin/vault \
 && /opt/openbao/bao version

ENV BAO_CONFIG_DIR=/opt/openbao/config
ENV BAO_ADDR=http://127.0.0.1:8200

# 8200/tcp is the primary OpenBao API and UI interface.
EXPOSE 8200

VOLUME ["/opt/openbao/config", "/opt/openbao/logs", "/opt/openbao/data"]

ENTRYPOINT ["/opt/openbao/docker-entrypoint.sh"]
CMD ["server", "-dev", "-dev-no-store-token"]
