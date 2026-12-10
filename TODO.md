# To do

- [ ] **PiG's OS from the repo.** AdGuard Home is in Ansible
      (`playbooks/adguard.yml`), but the Raspberry Pi OS below it is still the
      one set up by hand. Rebuild it from the repo once a fresh SD card is
      possible; with a second card, the home is without DNS only for the
      swap:
      - an image playbook like `proxmox-isos.yml`: Raspberry Pi OS Lite
        (arm64) with a pinned version and checksum, plus cloud-init's
        `user-data` and `network-config` for the boot partition (hostname,
        fixed address 192.168.0.53, no password login over SSH);
      - users: `ansible` for Ansible, with the homelab key and sudo with a
        password (`pig_sudo_password` becomes its password); `huthcn` with
        the homelab key instead of the personal key it has now;
      - then `playbooks/pig.yml` (automatic updates, already in place) and
        `playbooks/adguard.yml`. The AdGuard Home from its install script
        (`/opt/AdGuardHome`, service `AdGuardHome`), kept as the way back,
        goes with the old card.

- [ ] **Second YubiKey as a backup for the SOPS key.** For now the age key
      exists only on one YubiKey. If that stick gets lost, the encrypted
      secrets in the repo can't be decrypted anymore and have to be issued
      again. Once a second YubiKey is there, follow "Replacing the key" in
      [security/SOPS.md](security/SOPS.md#replacing-the-key) (the part for a
      second YubiKey): a key with the same policies, its recipient next to the
      first one, `sops updatekeys`. Keep the second stick somewhere other than
      the first.

      Deliberately no backup key in Bitwarden: a breach there would open
      every secret in this public repo.
      See [security/SOPS.md](security/SOPS.md).

- [ ] **Let's Encrypt on the MikroTiks themselves.** For now, Ansible fetches
      the certificates for busquets, xavi and kroos (DNS-01 at Cloudflare,
      names under `lab.christianhuth.dev`) and uploads them to the devices.
      RouterOS's own ACME client can't do that yet:
      - for your own domains, it only does HTTP-01, which needs port 80 open to
        the internet;
      - it only does DNS-01 for MikroTik's `sn.mynetname.net` names, which
        contain the serial number and point to the home IP.

      Watch the RouterOS changelogs for DNS-PERSIST-01 (or DNS-01 for your own
      domains). Once it's there, switch to `/certificate enable-ssl-certificate`
      on the devices: renewal happens on the device, and there is no token on
      it. See the [feature request](https://forum.mikrotik.com/t/feature-request-letsencrypt-certs-via-dns-challenge/182634).

- [ ] **Proxmox without the Cloudflare token (DNS-PERSIST-01).** Proxmox
      renews its certificates itself through DNS-01, where every order needs a
      new TXT record. So the Cloudflare token sits on every node
      (`/etc/pve/priv/acme/plugins.cfg`), and it can change every record in
      `christianhuth.dev`. With DNS-PERSIST-01, one fixed TXT record per name
      (`_validation-persist.<name>`, naming `letsencrypt.org` and Proxmox's
      ACME account) replaces the changing ones: `playbooks/dns.yml` would set
      it once, and the plugin with the token could go from the nodes. Needs
      both:
      - Let's Encrypt in production: planned for Q2 2026, on hold since June
        2026 until the draft changes
        ([status](https://community.letsencrypt.org/t/dns-persist-01-deployment-status-and-timeline/246468));
      - Proxmox's ACME client, which so far does HTTP-01 and DNS-01 (acme.sh
        plugins) only.

- [ ] **Renew the certificates by mid-January 2027.** The MikroTiks' expire on
      2027-02-18, the NAS's, AdGuard Home's and the JetKVMs' around the same
      time. Run `ansible-playbook ansible/playbooks/mikrotik-certs.yml`,
      `ansible-playbook ansible/playbooks/nas-certs.yml`,
      `ansible-playbook ansible/playbooks/adguard.yml` and
      `ansible-playbook ansible/playbooks/jetkvm-certs.yml`; they only renew
      within 30 days of expiry, so running them more often does no harm. The
      Proxmox nodes renew theirs themselves.

- [ ] **pep as a TalosCluster.** For now pep is a TalosControlPlane alone
      (`gitops/apps/hub/talos-operator/talos-operator/templates/pep.yaml`);
      a TalosCluster around it shows pep as a cluster in talos-operator's UI
      and is the only way to the operator's PXE boot stack
      (`pxeServerSpec`, `ENABLE_PXE_BOOT_STACK`), which could replace the ISO
      on the JetKVMs. It adds nothing else: the same fields as the
      TalosControlPlane, and TalosClusterAddons select TalosControlPlanes.
      Mind, as of v0.8.0:
      - with the control plane inline, the TalosCluster creates the
        TalosControlPlane of its own name and overwrites its spec on every
        run, so pep's spec moves into the TalosCluster;
      - with `controlPlaneRef` instead, pep's TalosControlPlane stays as it
        is, but deleting the TalosCluster still deletes the TalosControlPlane
        and TalosWorker *of the TalosCluster's name*, referenced or not
        (`handleDelete`): with both named `pep`, that is pep's.

      Look at the PXE stack first (what it needs from busquets' DHCP, host
      network, privileges), then decide between inline and reference.

- [ ] **New kubeconfig and talosconfig for pep by mid-November 2027.** Their
      client certificates expire on 2027-12-03. Not with `02-get-configs.sh`,
      whose Secrets hold the same certificates: a talosconfig from the PKI's
      backup, then a kubeconfig through Talos
      ([platforms/talos/talos-operator](platforms/talos/talos-operator/README.md#renewing-access)).
