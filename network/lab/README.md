# Network lab

A [containerlab](https://containerlab.dev) copy of the homelab network, to try
out RouterOS configs (VLANs, DNS, routing, firewall) before they go onto the
real devices.

```
isp ── busquets ── xavi ── kroos ── client
        (hAP ax³)   │ (CRS310) (CRS310)
                    ├── minipc1..3   (xavi ether1-6, two ports each)
                    └── adguard      (xavi sfp-sfpplus1, 192.168.0.53)
```

| Node                  | What it is                                                                       |
| --------------------- | -------------------------------------------------------------------------------- |
| busquets, xavi, kroos | MikroTik CHR 7.24.4 (same version as the switches), booted with your exports     |
| isp                   | Linux: DHCP for busquets' WAN, NAT to the real internet                          |
| adguard               | AdGuard Home on 192.168.0.53 (web UI: <http://localhost:8053>, admin/adminadmin) |
| minipc1..3, client    | Linux test clients (network-multitool: dig, curl, iperf3, tcpdump, ...)          |

## One-time setup

1. containerlab comes from the nix-config (`home/containerlab.nix`).
2. containerlab insists on the `ip_tables`/`ip6_tables` kernel modules being
   loaded. That is the only thing that needs root:

   ```bash
   printf 'ip_tables\nip6_tables\n' | sudo tee /etc/modules-load.d/containerlab.conf
   sudo modprobe -a ip_tables ip6_tables
   ```

3. Build the RouterOS image (downloads CHR from mikrotik.com, takes a minute or two):

   ```bash
   ./lab.sh image
   ```

## Usage

```bash
./lab.sh deploy           # render configs, start the lab from scratch (~1 min until the CHRs are up)
./lab.sh skipped          # config lines the CHRs did not accept -- check after every deploy
./lab.sh ssh xavi         # RouterOS CLI (also: ssh -p 2201/2202/2203 admin@localhost, password admin)
docker exec -it clab-homelab-minipc1 sh   # a shell on a client
./lab.sh destroy
```

Winbox: `localhost:8201` (busquets), `:8202` (xavi), `:8203` (kroos).

The workflow for a config change: edit a copy of the export (e.g.
`../xavi.rsc`), point `CONFIGS` at the top of `lab.sh` to it, `./lab.sh deploy`,
test from the clients. Every deploy starts from a clean CHR, so what you test is
exactly what the file says.

## How it works

**Rootless.** containerlab normally wants root and a rootful Docker. `lab.sh`
runs it inside rootless Docker's user namespace instead, where it is root as far
as the namespaces it creates are concerned. Consequence: the nodes' management
IPs (172.20.20.x) are only reachable from inside that namespace, which is why
SSH, Winbox and the AdGuard UI are published on localhost ports.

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
- busquets' port to xavi is **ether2**.
- AdGuard is on xavi's **sfp-sfpplus1**.
- The mini PCs sit on xavi ether1+2, 3+4, 5+6.

## Pitfalls already worked around (in `homelab.clab.yml`)

Linux endpoints next to vrnetlab VMs need TX checksum offload off and MTU 1500,
otherwise ICMP works but TCP/UDP silently do not. Keep both when adding nodes.
