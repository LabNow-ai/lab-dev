#!/usr/bin/env bash

source /opt/utils/script-utils.sh

setup_selkies_bundle() {
  local architecture release_url selkies_version archive_name
  local archive checksum_manifest license_file

  architecture="$(uname -m)"
  [[ "${architecture}" =~ ^(x86_64|aarch64)$ ]] || {
    echo "Unsupported architecture for Selkies: $(uname -m)" >&2
    return 1
  }

  release_url="$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/selkies-project/selkies/releases/latest)"
  selkies_version="${release_url##*/}"
  selkies_version="${selkies_version#v}"
  [[ "${selkies_version}" =~ ^[0-9]+([.][0-9]+)*(-[0-9A-Za-z.-]+)?$ ]] || {
    echo "Could not determine Selkies release version from: ${release_url}" >&2
    return 1
  }

  archive_name="selkies-${selkies_version}-${architecture}-linux-gnu.tar.gz"
  archive="/tmp/${archive_name}"
  checksum_manifest=/tmp/selkies-SHA256SUMS
  license_file=/tmp/selkies-LICENSE
  echo "Installing Selkies ${selkies_version} for ${architecture}"

  curl -fsSL \
    "https://github.com/selkies-project/selkies/releases/download/${selkies_version}/${archive_name}" \
    -o "${archive}"
  curl -fsSL \
    "https://github.com/selkies-project/selkies/releases/download/${selkies_version}/SHA256SUMS" \
    -o "${checksum_manifest}"
  (
    cd /tmp
    awk -v file="${archive_name}" '$2 == file { print; found=1 } END { if (!found) exit 1 }' \
      "${checksum_manifest}" | sha256sum -c -
  )

  mkdir -p /opt/selkies
  tar -xzf "${archive}" --strip-components=1 -C /opt/selkies
  rm -f "${archive}" "${checksum_manifest}"

  curl -fsSL "https://raw.githubusercontent.com/selkies-project/selkies/${selkies_version}/LICENSE" -o "${license_file}"
  test -s "${license_file}"
  install -D -m 644 "${license_file}" /opt/selkies/share/selkies/LICENSE
  rm -f "${license_file}"
}

setup_selkies_remove_legacy_desktops() {
  local package
  local -a obsolete_packages=(
    openbox labwc weston
    xfce4 xfce4-goodies xfce4-session xfce4-panel xfce4-settings
    xfce4-appfinder xfdesktop4 xfwm4 xfconf
  )
  local -a installed_obsolete_packages=()

  for package in "${obsolete_packages[@]}"; do
    if dpkg-query -W -f='${db:Status-Status}' "${package}" 2>/dev/null | grep -qx installed; then
      installed_obsolete_packages+=("${package}")
    fi
  done

  if ((${#installed_obsolete_packages[@]})); then
    apt-get -qq update
    apt-get -qq purge -y --no-install-recommends "${installed_obsolete_packages[@]}"
  fi
}

setup_selkies_runtime_packages() {
  setup_selkies_remove_legacy_desktops
  install_apt /opt/selkies/install_list_selkies.apt
}

setup_gui_user() {
  curl -fsSL https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o /tmp/chrome.deb \
    && apt-get update \
    && apt-get install -y /tmp/chrome.deb fonts-liberation fonts-noto-cjk fonts-noto-color-emoji \
    && rm -rf /tmp/chrome.deb /var/lib/apt/lists/* ;

  groupadd --gid 1001 me
  useradd --uid 1001 --gid 1001 --create-home \
    --home-dir /home/me \
    --shell /bin/bash me

  install -d -o me -g me -m 750 /home/me
  install -m 755 /opt/selkies/x-www-browser.sh /usr/local/bin/x-www-browser
}

setup_selkies() {
  setup_selkies_bundle
  setup_selkies_runtime_packages
  setup_gui_user
}
