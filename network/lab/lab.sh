#!/usr/bin/env bash
# Runs the homelab lab on rootless Docker. See README.md.
#
#   ./lab.sh image             build the RouterOS CHR image (once per RouterOS version)
#   ./lab.sh deploy            render the configs and (re)start the lab from scratch
#   ./lab.sh destroy           stop and remove the lab
#   ./lab.sh render            only render the configs into rendered/
#   ./lab.sh ssh <node>        RouterOS CLI of busquets, xavi or kroos
#   ./lab.sh skipped           config lines the CHRs rejected during import
#   ./lab.sh clab <args...>    any other containerlab command, e.g. "clab inspect"
set -euo pipefail
cd "$(dirname "$0")"

ROUTEROS_VERSION=7.24.4
VRNETLAB_REF=da55d7c # srl-labs/vrnetlab, 2026-10-03

# Which export each MikroTik node boots with. Point these at the config you
# want to test -- typically a copy of the baseline that you are changing.
declare -A CONFIGS=(
    [busquets]=busquets-standin.rsc
    [xavi]=../xavi-baseline.rsc
    [kroos]=../kroos-baseline.rsc
)

TOPO=homelab.clab.yml
declare -A SSH_PORT=([busquets]=2201 [xavi]=2202 [kroos]=2203)

render() {
    rm -rf rendered
    mkdir -p rendered/adguard
    # the keys in your agent are allowed in as admin, next to the password admin
    ssh-add -L > rendered/ssh-keys 2>/dev/null || true
    for node in "${!CONFIGS[@]}"; do
        awk -v keys=rendered/ssh-keys -f render.awk "${CONFIGS[$node]}" > "rendered/$node.rsc"
        echo "rendered/$node.rsc  <-  ${CONFIGS[$node]}"
    done
    cp adguard/AdGuardHome.yaml rendered/adguard/
}

# containerlab wants root because it creates veth pairs and network namespaces.
# Rootless Docker already runs in a user namespace where we ARE root, so run
# containerlab in there -- the namespaces it creates are the ones dockerd lives
# in. Two adjustments for that namespace:
#   - /run/netns there is a copy owned by the real root, so bind a dir of ours
#   - containerlab talks to the rootless socket
clab() {
    if ! grep -q '^ip_tables ' /proc/modules || ! grep -q '^ip6_tables ' /proc/modules; then
        echo "containerlab needs the ip_tables and ip6_tables kernel modules. Once, as root:" >&2
        echo "  printf 'ip_tables\nip6_tables\n' | sudo tee /etc/modules-load.d/containerlab.conf" >&2
        echo "  sudo modprobe -a ip_tables ip6_tables" >&2
        exit 1
    fi
    local netns="$XDG_RUNTIME_DIR/containerlab-netns"
    mkdir -p "$netns"
    nsenter -U --preserve-credentials -m -n \
        -t "$(cat "$XDG_RUNTIME_DIR/dockerd-rootless/child_pid")" --wd="$PWD" \
        unshare -m sh -c 'mount --bind "$0" /run/netns && exec "$@"' "$netns" \
        env DOCKER_HOST="unix://$XDG_RUNTIME_DIR/docker.sock" \
        "$(readlink -f "$(command -v containerlab)")" "$@"
}

image() {
    local img="vrnetlab/mikrotik_routeros:$ROUTEROS_VERSION"
    if docker image inspect "$img" >/dev/null 2>&1; then
        echo "$img already exists"
        return
    fi
    local tmp
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' RETURN
    git clone -q https://github.com/srl-labs/vrnetlab "$tmp/vrnetlab"
    git -C "$tmp/vrnetlab" checkout -q "$VRNETLAB_REF"
    cd "$tmp/vrnetlab/mikrotik/routeros"
    curl -fSLO "https://download.mikrotik.com/routeros/$ROUTEROS_VERSION/chr-$ROUTEROS_VERSION.vmdk.zip"
    unzip -q "chr-$ROUTEROS_VERSION.vmdk.zip"
    # Ubuntu's docker.io has no buildx plugin, so use the classic builder.
    DOCKER_BUILDKIT=0 nix shell nixpkgs#gnumake -c make docker-image DOCKER_BUILD_CMD="docker build"
}

ros() { # ros <node> [command] -- via the published SSH port
    local node=$1
    shift
    [[ -n ${SSH_PORT[$node]:-} ]] || { echo "unknown MikroTik node: $node" >&2; exit 1; }
    ssh -p "${SSH_PORT[$node]}" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o LogLevel=ERROR admin@localhost "$@"
}

case "${1:-}" in
    image) image ;;
    render) render ;;
    deploy) render && clab deploy -t "$TOPO" --reconfigure ;;
    destroy) clab destroy -t "$TOPO" --cleanup ;;
    clab) shift && clab "$@" ;;
    ssh) ros "${2:?node}" ;;
    skipped)
        for node in "${!CONFIGS[@]}"; do
            echo "== $node"
            ros "$node" '/log print without-paging where message~"lab-skip|lab: config import finished"'
        done
        ;;
    *) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' && exit 1 ;;
esac
