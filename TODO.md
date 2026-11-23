# To do

- [ ] **NAS certificate, from Monday 2026-11-23 around 07:40.** Let's
      Encrypt's limit of 5 certificates per week for the same names
      (`nas.lab.christianhuth.dev` + `*.nas.lab.christianhuth.dev`) is used up
      until then. Meanwhile DSM serves the staging certificate
      (`https://192.168.0.55:5001` works after a warning). Then:
      - `ansible-playbook ansible/playbooks/nas-certs.yml`: replaces the
        staging certificate, keeps DSM's assignments, checks DSM and every
        service.
      - In Plex: *Settings → Network → Custom server access URLs*:
        `https://plex.nas.lab.christianhuth.dev:443`.

      Don't run it earlier: Let's Encrypt answers 429, and the playbook
      silently retries for about 20 minutes at "Order the certificate".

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

- [ ] **Certificates for the JetKVMs.** `jk-01..03.lab.christianhuth.dev`
      resolve, but the browser blocks the names: `.dev` is HSTS-preloaded and
      the JetKVMs have no valid certificate, so for now they are reached by IP
      (`http://192.168.10.21` etc.). Find out whether the JetKVM firmware
      takes a certificate of its own (HTTPS settings, or an API to upload
      one). If it does, give them Let's Encrypt certificates through Ansible,
      like the MikroTiks and the NAS (`playbooks/tasks/acme-*.yml`).

- [ ] **Renew the certificates by mid-January 2027.** The MikroTiks' expire on
      2027-02-18. Run `ansible-playbook ansible/playbooks/mikrotik-certs.yml`
      and `ansible-playbook ansible/playbooks/nas-certs.yml`; both only renew
      within 30 days of expiry, so running them more often does no harm.
