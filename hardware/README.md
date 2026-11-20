# Hardware

What runs in the homelab. IPs are the current ones; the address plan lives in
[../network](../network). `?` = not documented yet.

| Name     | Model                               | Role                                   | IP           | Connected to                 |
| -------- | ----------------------------------- | -------------------------------------- | ------------ | ---------------------------- |
| busquets | MikroTik hAP ax³                    | router, DHCP, wifi                     | 192.168.0.1  | ISP (?), kroos ether8        |
| xavi     | MikroTik CRS310-8G+2S+              | switch                                 | 192.168.0.8  | kroos                        |
| kroos    | MikroTik CRS310-8G+2S+              | switch                                 | 192.168.0.6  | busquets, xavi               |
| M5-01    | GMKtec NucBox M5 Ultra              | private cloud + Kubernetes             | ?            | xavi ether1 + ether2         |
| M5-02    | GMKtec NucBox M5 Ultra              | private cloud + Kubernetes             | ?            | xavi ether3 + ether4         |
| M5-03    | GMKtec NucBox M5 Ultra              | private cloud + Kubernetes             | ?            | xavi ether5 + ether6         |
| JK-01    | JetKVM + DC Power Control Extension | KVM over IP and power for M5-01        | ?            | kroos ether3                 |
| JK-02    | JetKVM + DC Power Control Extension | KVM over IP and power for M5-02        | ?            | kroos ether4                 |
| JK-03    | JetKVM + DC Power Control Extension | KVM over IP and power for M5-03        | ?            | kroos ether5                 |
| PiG      | Raspberry Pi 3 Model B+             | AdGuard Home, DNS for the whole home   | 192.168.0.53 | kroos ether2                 |
| ?        | Synology DS920+                     | NAS                                    | 192.168.0.55 | xavi ether7 (1 of 2 ports)   |
| --       | LogiLink PDU9C03                    | PDU                                    | --           | --                           |
| sos      | gaming PC                           | gaming (SteamOS)                       | DHCP         | kroos ether7                 |
| ? (x3)   | docking station ?                   | laptop docks                           | DHCP         | one of them: kroos ether6    |

Switch ports and patch panel: [../network/README.md](../network/README.md#port-assignments).

## Rack

Samson SRK12: 12U, 18" (about 46 cm) deep, steel, on casters.

From top to bottom:

| Height | Device       | Mount                                                                                                                           |
| ------ | ------------ | ------------------------------------------------------------------------------------------------------------------------------- |
| 1U     | patch panel  | DeLock 19" coupler patch panel, 24x Cat.6                                                                                       |
| 1U     | xavi + kroos | MikroTik RMK-2/10 (two 200 mm devices side by side)                                                                             |
| 2U     | M5-01..03    | shelf (for now)                                                                                                                 |
| 1U     | JK-01..03    | [modular 1U mount for up to 6 JetKVMs](https://www.etsy.com/de/listing/4467473680/jetkvm-1-6-gerate-19-zoll-1u-modular) (Etsy) |
| 4U     | NAS          | shelf                                                                                                                           |
| 3x 1U  | --           | blanking panels                                                                                                                 |

All 12U are used in front. The PDU (LogiLink PDU9C03, 1U, own 19" brackets)
is mounted at the back, in U2 counted from the bottom (U11 from the top); U1
below it is free. Its sockets face into the rack, so only a single power cable
leaves the rack.

## Specs

### GMKtec NucBox M5 Ultra (x3)

- CPU: AMD Ryzen 7 7730U, 8 cores / 16 threads (Zen 3, 15 W)
- RAM: 32 GB DDR4-3200
- Storage: 1 TB + 2 TB NVMe, both Kioxia Exceria Plus G3 (the 2 TB was added later)
- Network: 2x 2.5 GbE (Realtek RTL8125), wifi 6E
- Power: external DC power supply, run through the JetKVM DC Power Control
  Extension
- BIOS: the "restore on AC power loss" option has to be set to *power on*.
  Otherwise switching the DC power back on through the JetKVM leaves the
  machine off.

### JetKVM + DC Power Control Extension (x3)

- The extension sits in the mini PC's DC power line (5.5/2.5 mm, 9-20 V, max
  5 A), so the JetKVM can switch the mini PC's power and power-cycle it.
- The extension takes 5 V on its own USB-C port and powers the JetKVM through
  the extension cable. That keeps the JetKVM up while the mini PC is off.

### MikroTik CRS310-8G+2S+ (x2)

- 8x 2.5 GbE, 2x SFP+ (10 GbE)
- RouterOS 7.24.4

### MikroTik hAP ax³

- 1x 2.5 GbE, 4x 1 GbE, wifi 6 (dual band)

### Raspberry Pi 3 Model B+ (PiG)

- Rev 1.3
- CPU: Broadcom BCM2837B0, 4x Cortex-A53, 1.4 GHz
- RAM: 1 GB
- Network: Gigabit Ethernet over USB 2.0 (about 300 Mbit/s in practice),
  wifi 5 (dual band)
- Boot medium: SD card

### Synology DS920+

- Intel Celeron J4125, 4 GB RAM (+1 slot)
- 4 bays, 2x M.2 NVMe
- 2x 1 GbE

### LogiLink PDU9C03

- 1U, 9x Schuko, 16 A, 2 m cable, no on/off switch
