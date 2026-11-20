# Network lab

A [containerlab](https://containerlab.dev) copy of the homelab network, to try
out RouterOS configs (VLANs, DNS, routing, firewall) before they go onto the
real devices.

```
isp ── busquets ── kroos ── xavi ── minipc1..3   (xavi ether1-6, two ports each)
       (hAP ax³)   (CRS310) (CRS310)
                     │
                     ├── adguard   (kroos ether2, 192.168.0.53)
                     └── client    (kroos ether7, where the gaming PC sos is)
```

The links follow the real cabling in [../README.md](../README.md#port-assignments).
The NAS, the JetKVMs and the docking station are not part of the lab.

| Node                  | What it is                                                                       |
| --------------------- | -------------------------------------------------------------------------------- |
| busquets, xavi, kroos | MikroTik CHR 7.24.4 (same version as the switches), booted with your exports     |
| isp                   | Linux: DHCP for busquets' WAN, NAT to the real internet                          |
| adguard               | AdGuard Home on 192.168.0.53 (web UI: <http://localhost:8053>, admin/adminadmin) |
| minipc1..3, client    | Linux test clients (network-multitool: dig, curl, iperf3, tcpdump, ...)          |

## One-time setup

1. containerlab comes from the nix-config (`home/containerlab.nix`). There,
   `containerlab` is a wrapper that asks for the sudo password itself -- don't
   put `sudo` in front (sudo would not find it anyway: its `secure_path` does
   not contain the Nix profile).
2. It runs against the **rootful** Docker daemon (`/var/run/docker.sock`), the
   same one the VSCodium extension uses -- not the rootless one ddev uses.
3. Build the RouterOS image into that daemon (downloads CHR from mikrotik.com,
   takes a minute or two):

   ```bash
   ./lab.sh image
   ```

## Usage

```bash
./lab.sh deploy           # render configs, start the lab from scratch (~1 min until the CHRs are up; asks for sudo)
./lab.sh skipped          # config lines the CHRs did not accept -- check after every deploy
./lab.sh ssh xavi         # RouterOS CLI (also: ssh -p 2201/2202/2203 admin@localhost, password admin)
docker --context default exec -it clab-homelab-minipc1 sh   # a shell on a client
./lab.sh destroy
```

Winbox: `localhost:8201` (busquets), `:8202` (xavi), `:8203` (kroos).

The workflow for a config change: edit a copy of the export (e.g.
`../xavi.rsc`), point `CONFIGS` at the top of `lab.sh` to it, `./lab.sh deploy`,
test from the clients. Every deploy starts from a clean CHR, so what you test is
exactly what the file says.

**From the VSCodium extension:** it deploys `homelab.clab.yml` as it is and
knows nothing about `lab.sh`, so it boots whatever is in `rendered/`. Run
`./lab.sh render` first whenever a config or `CONFIGS` changed. `lab.sh` and the
extension manage the same lab, so deploying in one and destroying in the other
is fine.

All published ports are bound to localhost only -- the routers' admin/admin
and AdGuard's login are not reachable from the LAN.

## How it works

**Root.** containerlab needs root to create the veth pairs and network
namespaces that wire the nodes together, and a rootful Docker daemon to run
them. The nodes' management addresses live on a Docker network Docker picks
freely; nothing relies on them. SSH, Winbox and the AdGuard UI are published on
localhost ports instead.

**Port names.** vrnetlab reserves CHR's `ether1` for management.
`render.awk` renames it to `mgmt` and renames the remaining ports to the real
device's names, taken from the `# model =` line of the export. So the
production exports run unchanged, and in `homelab.clab.yml` **`ethN` is the Nth
port of the real device** (CRS310: eth9/eth10 = sfp-sfpplus1/2).

**Lenient import.** Every config line is wrapped so that a line CHR does not
support is logged as `lab-skip` (see `./lab.sh skipped`) instead of aborting the
import there.

## What the lab cannot tell you

- **Hardware offload.** CHR has no switch chip: `l3-hw-offloading`, `hw=yes`
  on bridge ports, `/interface ethernet switch ...` are skipped or have no
  effect. Inter-VLAN routing on the CRS310s *works* in the lab, but in
  software. Whether the real switch offloads it (and so routes at line rate) is
  something only the hardware shows.
- **Wifi** of the hAP ax³.
- **Throughput.** Unlicensed CHR is capped at 1 Mbit/s per interface. Fine for
  functional tests, meaningless for iperf numbers.

## Assumptions -- correct them if they are wrong

- **busquets runs `busquets-standin.rsc`**, a defconf-like stand-in, not the
  real config. Export the real one (read-only, changes nothing):
  `/export terse hide-sensitive file=busquets-baseline`, commit it as
  `../busquets-baseline.rsc` and point `CONFIGS[busquets]` at it. Then also fix
  the WAN: the real uplink type (DHCP/PPPoE/VLAN) may differ from the lab ISP.
- The cable from kroos ether8 goes into **ether2 on busquets** (busquets' end of that cable is not documented yet).

## Pitfalls already worked around (in `homelab.clab.yml`)

Linux endpoints next to vrnetlab VMs need TX checksum offload off and MTU 1500,
otherwise ICMP works but TCP/UDP silently do not. Keep both when adding nodes.
