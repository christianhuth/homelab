# proxmox-auto-install-assistant from Proxmox's own repository, to build the
# installation ISOs (ansible/playbooks/proxmox-isos.yml) on a machine that
# doesn't run Proxmox.
FROM debian:trixie
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates wget \
 && wget -qO /usr/share/keyrings/proxmox-archive-keyring.gpg \
      https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg \
 && printf '%s\n' 'Types: deb' 'URIs: http://download.proxmox.com/debian/pve' 'Suites: trixie' \
      'Components: pve-no-subscription' 'Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg' \
      > /etc/apt/sources.list.d/pve.sources \
 && apt-get update \
 && apt-get install -y --no-install-recommends proxmox-auto-install-assistant xorriso \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /work
