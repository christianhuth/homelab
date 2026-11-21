# To do

- [ ] **Second YubiKey as a backup for the SOPS key.** For now the age key
      exists only on one YubiKey. If that stick gets lost, the encrypted
      secrets in the repo can't be decrypted anymore and have to be issued
      again. Once a second YubiKey is there:
      - create a key on it with `age-plugin-yubikey`,
      - add its recipient (`age1yubikey1...`) to `.sops.yaml`,
      - run `sops updatekeys` on every encrypted file,
      - keep the second stick somewhere other than the first.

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

- [ ] **RouterOS 7.25.1 on all MikroTiks.** busquets runs 7.23.1, xavi and
      kroos 7.24.4; `routeros_version` is 7.25.1. Run
      `ansible-playbook ansible/playbooks/mikrotik-update.yml` (`--check`
      first). Afterwards build the lab's CHR image
      ([network/lab](network/lab/README.md)) with the same version.

- [ ] **Check the results of `mikrotik.yml`.**
      - The JetKVMs have 192.168.10.21-.23. They get them when they renew
        their lease, or right after a restart.
      - xavi and kroos have no IPv6 addresses left (`/ipv6 address print`).
        If they still do, the setting needs a reboot.

- [ ] **SOPS without typing the PIN.** With PIN policy *once*, every sops call
      asks for the PIN. Option: a new key in slot 2 with PIN policy *never* and
      touch policy *cached* (one touch per Ansible run), `sops updatekeys` on
      both files, then delete the key in slot 1. The price: a stolen YubiKey
      alone is then enough. See [security/SOPS.md](security/SOPS.md).

- [ ] **Install Proxmox.**
      - BIOS settings on all nodes
        ([platforms/proxmox](platforms/proxmox/README.md)).
      - Disk info from one node via the installer's debug shell (`lsblk`,
        `udevadm info` for `ID_PATH` and `ID_MODEL`).
      - Then `playbooks/proxmox-isos.yml`, and the installation through the
        JetKVMs.

- [ ] **Renew the certificates by mid-January 2027.** The MikroTiks' expire on
      2027-02-18. Run `ansible-playbook ansible/playbooks/mikrotik-certs.yml`
      and `ansible-playbook ansible/playbooks/nas-certs.yml`; both only renew
      within 30 days of expiry, so running them more often does no harm.
