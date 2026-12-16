# Distributed under the terms of the Modified BSD License.

setup_openbao() {
  ARCH="${TARGETARCH:-$(uname -m)}"
  case "${ARCH}" in
    x86_64|amd64) ARCH="amd64" ;;
    aarch64|arm64) ARCH="arm64" ;;
    arm|armv6|armv6l|armv7l) ARCH="armv6" ;;
    ppc64le|riscv64|s390x) ;;
    *)
      echo "Unsupported architecture for OpenBao: ${ARCH}" >&2
      return 1
      ;;
  esac

  VER_OPENBAO="$(curl -fsSL "https://api.github.com/repos/openbao/openbao/releases?per_page=100" \
    | jq -er '[.[] | select(.prerelease == false and (.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")))][0].tag_name | sub("^v"; "")')"
  PKG_OPENBAO="openbao_${VER_OPENBAO}_linux_${ARCH}.tar.gz"
  URL_OPENBAO="https://github.com/openbao/openbao/releases/download/v${VER_OPENBAO}/${PKG_OPENBAO}"

  echo "Installing OpenBao v${VER_OPENBAO} for arch ${ARCH} from: ${URL_OPENBAO}"
  mkdir -pv /tmp/openbao /opt/openbao
  curl -fSL "${URL_OPENBAO}" -o /tmp/openbao.tar.gz
  tar -xzf /tmp/openbao.tar.gz -C /tmp/openbao
  install -m 0755 -D /tmp/openbao/bao /opt/openbao/bao
  printf '%s\n' "${VER_OPENBAO}" > /opt/openbao/version
  rm -rf /tmp/openbao /tmp/openbao.tar.gz

  echo "@ Installed OpenBao: $(/opt/openbao/bao version)"
}
