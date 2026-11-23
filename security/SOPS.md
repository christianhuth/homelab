# Secrets with SOPS and age

This repo is public, but the code in it needs secrets: the Cloudflare API
token, the root password of the nodes, later login data for the MikroTiks,
WireGuard keys, and Talos or Kubernetes secrets. They live in the repo,
encrypted with [SOPS](https://getsops.io). The key for them is an
[age](https://age-encryption.org) key that exists only on a YubiKey.

## What the pieces are

- **age** is a small, modern encryption tool. It works with key pairs: the
  public key (the *recipient*, `age1...`) can only encrypt, the private key
  (the *identity*) decrypts.
- **age-plugin-yubikey** creates the private key inside the YubiKey's PIV
  applet. It can't be copied off the stick, so decrypting needs the stick.
  Whether it also needs the PIV PIN and a touch is fixed when the key is
  created; this repo's key needs neither (see
  [No PIN, no touch](#no-pin-no-touch)).
- **SOPS** encrypts the *values* in YAML, JSON, ENV or INI files and leaves the
  keys readable. A diff shows which secret changed without showing it.

```yaml
cloudflare_api_token: ENC[AES256_GCM,data:k3J9...,iv:...,tag:...,type:str]
sops:
    age:
        - recipient: age1yubikey1q...
          enc: |
            -----BEGIN AGE ENCRYPTED FILE-----
            ...
    lastmodified: "2026-11-20T21:00:00Z"
    mac: ENC[AES256_GCM,data:...]
```

How it works: SOPS encrypts all values of a file with a random data key
(AES-256-GCM). That data key is then encrypted once for every recipient and
stored in the `sops:` block at the end of the file. Anyone holding one of the
matching private keys can decrypt the data key, and with it the values. A MAC
over the whole file detects tampering.

Besides Ansible, Flux (natively), Argo CD (via KSOPS or helm-secrets) and
talhelper read SOPS files too. So the same mechanism carries over to the
Kubernetes layer later.

## Setup in this repo

| What                     | Where / value                                                     |
| ------------------------ | ----------------------------------------------------------------- |
| Tools                    | `sops`, `age`, `age-plugin-yubikey` from the dev shell (`flake.nix`, loaded by direnv) |
| Private key              | YubiKey 5C NFC (firmware 5.8.0), age-plugin-yubikey slot 2 (PIV slot `83`), name `homelab-sops`, PIN policy *never*, touch policy *never* |
| Public key (recipient)   | `age1yubikey1q2mnvrxzc7c8seuln6qkzu34unagzwese2ppdpf7wp2jpvchkacpcj5swn9`, listed in [`.sops.yaml`](../.sops.yaml) |
| Pointer to the key       | `~/.config/sops/age/keys.txt` on every laptop (not in the repo)   |
| Which files are encrypted | rules in [`.sops.yaml`](../.sops.yaml): everything named `*.sops.yaml` |
| Backup                   | none yet, see [../TODO.md](../TODO.md)                            |

The YubiKey's other applets are not touched: the SSH key (FIDO2) and
anything in the OpenPGP applet live elsewhere on the stick. The PIV PIN is
separate from the FIDO2 PIN.

## No PIN, no touch

The key needs neither the PIV PIN nor a touch, so sops and Ansible run
without any input. Chosen on 2026-11-23; until then a key with PIN policy
*once* (slot 1, deleted) asked for the PIN on every sops call.

The price:

- **A lost or stolen YubiKey opens every secret.** The encrypted files are in
  this public repo, so the stick alone is enough. If it goes missing, issue
  every secret again right away (see
  [If the YubiKey is lost](#if-the-yubikey-is-lost)).
- **While the stick is plugged in, anything running as your user can decrypt,
  unnoticed.**

The homelab SSH key on the same stick needs no touch either (see
[../platforms/proxmox](../platforms/proxmox/README.md)).

## Creating the key

Done once per YubiKey.

**Prerequisite on firmware 5.7 and newer.** These YubiKeys ship with an
AES-192 PIV management key (the default value). age-plugin-yubikey stops with
"Custom unprotected non-TDES management keys are not supported". The fix is a
random TDES management key that is stored on the stick and protected by the
PIV PIN:

```bash
ykman piv access change-management-key -a TDES --protect
# current management key: leave blank (= the default); then the PIV PIN
```

This also closes a gap: with the default management key, anyone holding the
stick can write to the PIV slots without knowing the PIN. `ykman piv info`
shows the state; it should no longer warn about a default management key.

Then create the key (without options, `age-plugin-yubikey` asks for each of
them):

```bash
cd ~/code/christianhuth/homelab && direnv allow   # loads the tools
age-plugin-yubikey --generate --slot 2 --name homelab-sops \
  --pin-policy never --touch-policy never
```

- **Slot** (`--slot`): one of the 20 PIV "retired" slots (`82`-`95`, given as
  1-20). Any free one works; a filled slot is only overwritten with `--force`.
- **Name** (`--name`): a label, e.g. `homelab-sops`.
- **PIN policy** (`--pin-policy`): *once* asks for the PIN once per session
  (for sops: on every call); *always* asks every time; *never* doesn't ask.
- **Touch policy** (`--touch-policy`): *cached* means one touch counts for 15
  seconds; *always* needs a touch for every decryption; *never* needs none.
- It asks for the PIV PIN, which unlocks the management key. If the PIV PIN
  is still the factory default (`123456`), it asks for a new PIN and PUK.

The policies are fixed when the key is created. Changing them means a new key
(see [Replacing the key](#replacing-the-key)).

Then tell sops where the key is, and print the public key:

```bash
mkdir -p ~/.config/sops/age
age-plugin-yubikey --identity > ~/.config/sops/age/keys.txt
age-plugin-yubikey --list
```

The `AGE-PLUGIN-YUBIKEY-1...` line in `keys.txt` is not a secret. It only
points sops to the stick and slot that hold the key. `keys.txt` holds nothing
else here, so it gets overwritten. `--list` prints the recipient
`age1yubikey1...`, which goes into `.sops.yaml`.

## Replacing the key

For example to change the policies. The old key decrypts one last time,
then gets deleted:

```bash
# 1. New key in a free slot
age-plugin-yubikey --generate --slot <free slot> --name homelab-sops \
  --pin-policy never --touch-policy never
# 2. Its recipient into .sops.yaml, in place of the old one
age-plugin-yubikey --list
# 3. Encrypt the data key for the new recipient (the old key decrypts it)
sops updatekeys -y ansible/inventory/group_vars/all/secrets.sops.yaml
sops updatekeys -y ansible/inventory/group_vars/all/acme.sops.yaml
# 4. Point sops at the stick's keys, and check that the new one decrypts
age-plugin-yubikey --identity > ~/.config/sops/age/keys.txt
ansible-playbook ansible/playbooks/check.yml
# 5. Only after 4 worked: delete the old key (PIV slot, e.g. 82 for slot 1)
ykman piv keys delete <old PIV slot>
ykman piv certificates delete <old PIV slot>
age-plugin-yubikey --identity > ~/.config/sops/age/keys.txt
```

Then on every other laptop, with the stick plugged in:
`age-plugin-yubikey --identity > ~/.config/sops/age/keys.txt`.

For a second YubiKey: step 1 on the second stick; step 2 adds its recipient
next to the first one (comma-separated) instead of replacing it; step 3; step
4 with both sticks plugged in, so `keys.txt` gets both. No step 5.

## Using another laptop

The key travels with the YubiKey, so nothing changes in the repo:

1. `sudo apt install pcscd` (the service that talks to the YubiKey's PIV
   applet).
2. Nix with direnv, and `direnv allow` in the repo.
3. With the stick plugged in:
   `age-plugin-yubikey --identity > ~/.config/sops/age/keys.txt`

## Everyday use

```bash
sops edit path/to/file.sops.yaml      # opens decrypted in $EDITOR, saves encrypted;
                                      # also creates a new file by the rules in .sops.yaml
sops decrypt path/to/file.sops.yaml   # prints the decrypted content
sops updatekeys path/to/file.sops.yaml  # after a change of recipients in .sops.yaml
```

Never `git add` a decrypted copy. Only files that still have their `sops:`
block belong in the repo.

## In Ansible

The collection [`community.sops`](https://docs.ansible.com/ansible/latest/collections/community/sops/)
calls the `sops` binary, which in turn has the YubiKey decrypt (with this
repo's key without PIN or touch).

1. Install the collection (`ansible/requirements.yml`):

   ```yaml
   collections:
     - name: community.sops
   ```

2. Enable its vars plugin in `ansible/ansible.cfg`:

   ```ini
   [defaults]
   vars_plugins_enabled = host_group_vars,community.sops.sops
   ```

   Ansible now decrypts every `*.sops.yaml` in `group_vars/` and `host_vars/`
   by itself, just like a plain vars file.

3. Put the secrets in `ansible/inventory/group_vars/all/secrets.sops.yaml`
   (created and edited with `sops edit`), and use them like any variable:

   ```yaml
   - name: Create the DNS record
     community.general.cloudflare_dns:
       api_token: "{{ cloudflare_api_token }}"
       ...
     no_log: true   # keeps the secret out of Ansible's output
   ```

For a single value outside `group_vars` there is also a lookup:

```yaml
token: "{{ lookup('community.sops.sops', 'path/to/file.sops.yaml', extract='[\"cloudflare_api_token\"]') }}"
```

## If the YubiKey is lost

The key needs no PIN, so whoever has the stick can decrypt every secret in
this repo. And without a second key, you can't decrypt them anymore. So
right away:

1. Issue every secret again, and revoke or change the old ones first: the
   Cloudflare token, the passwords of the MikroTiks' and DSM's `ansible`
   users, root's password on the nodes (through the JetKVM console or by
   reinstalling), the Let's Encrypt account key, and so on.
2. Replace the homelab SSH key, which lives on the stick too (see
   [../platforms/proxmox](../platforms/proxmox/README.md)).
3. Create a new key on a new stick and put its recipient in `.sops.yaml`.
4. Write the new values into fresh `*.sops.yaml` files.

Secrets that the lab generated itself, such as a cluster's PKI, can't be
issued again; that cluster gets rebuilt.
