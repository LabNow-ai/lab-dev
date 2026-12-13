# Distributed under the terms of the Modified BSD License.

ARG BASE_NAMESPACE
ARG BASE_IMG="base"

FROM ${BASE_NAMESPACE:+$BASE_NAMESPACE/}${BASE_IMG}

LABEL maintainer="postmaster@labnow.ai"

SHELL ["/bin/bash", "--login", "-o", "pipefail", "-c"]

COPY work/ /opt/selkies/

RUN set -eux \
 && chmod +x /opt/selkies/*.sh \
 && source /opt/selkies/script-setup-gui.sh && setup_selkies \
 && rm -rf /opt/selkies/script-setup-gui.sh /opt/selkies/install_list_selkies.apt /opt/selkies/x-www-browser.sh \
 && install__clean

ENV PATH=/opt/selkies/bin:/opt/conda/bin:${PATH} \
    SELKIES_WAYLAND=false \
    SELKIES_WM=true \
    SELKIES_DESKTOP=true \
    SELKIES_MODE=websockets \
    SELKIES_ADDR=0.0.0.0 \
    SELKIES_PORT=8080 \
    SELKIES_RUN_AS_ROOT=false

EXPOSE 8080
WORKDIR /opt/selkies

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/opt/selkies/docker-entrypoint.sh"]
