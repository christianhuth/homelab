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
  applet. It can't be copied off the stick. Decrypting needs the stick, its
  PIN and a touch.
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
| Private key              | YubiKey 5C NFC (firmware 5.8.0), age-plugin-yubikey slot 1 (PIV slot `82`), name `homelab`, PIN policy *once*, touch policy *never* |
| Public key (recipient)   | `age1yubikey1qda4fqux6vx86ccaw49xzvm23may4462xg8n8va3338gn572qqams3x8mvl`, listed in [`.sops.yaml`](../.sops.yaml) |
| Pointer to the key       | `~/.config/sops/age/keys.txt` on every laptop (not in the repo)   |
| Which files are encrypted | rules in [`.sops.yaml`](../.sops.yaml): everything named `*.sops.yaml` |
| Backup                   | none yet, see [../TODO.md](../TODO.md)                            |

The YubiKey's other applets are not touched: the SSH key (FIDO2) and
anything in the OpenPGP applet live elsewhere on the stick. The PIV PIN is
separate from the FIDO2 PIN.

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

Then create the key:

```bash
cd ~/code/christianhuth/homelab && direnv allow   # loads the tools
age-plugin-yubikey                                # interactive
```

The interactive part asks for:

- **Slot:** one of the 20 PIV "retired" slots (`82`-`95`, shown as 1-20). Any
  free one works.
- **Name:** e.g. `homelab-sops`.
- **PIN policy:** *once* asks for the PIN once per session; *always* asks every
  time; *never* doesn't ask.
- **Touch policy:** *cached* means one touch counts for 15 seconds; *always*
  needs a touch for every decryption; *never* needs none.
- If the PIV PIN is still the factory default (`123456`), it asks for a new
  PIN and PUK.

The policies are fixed when the key is created. Changing them means creating
a new key and re-encrypting.

Then tell sops where the key is, and print the public key:

```bash
mkdir -p ~/.config/sops/age
age-plugin-yubikey --identity >> ~/.config/sops/age/keys.txt
age-plugin-yubikey --list
```

The `AGE-PLUGIN-YUBIKEY-1...` line in `keys.txt` is not a secret. It only
points sops to the stick and slot that hold the key. `--list` prints the
recipient `age1yubikey1...`, which goes into `.sops.yaml`.

## Using another laptop

The key travels with the YubiKey, so nothing changes in the repo:

1. `sudo apt install pcscd` (the service that talks to the YubiKey's PIV
   applet).
2. Nix with direnv, and `direnv allow` in the repo.
3. With the stick plugged in:
   `age-plugin-yubikey --identity >> ~/.config/sops/age/keys.txt`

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
calls the `sops` binary, which in turn asks the YubiKey for PIN and touch.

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

Without a second key there is no way to decrypt the files again. Then:

1. Create a new key on a new stick and put its recipient in `.sops.yaml`.
2. Issue every secret again: a new Cloudflare token, new passwords (set on the
   nodes through the JetKVM console or by reinstalling), and so on.
3. Write the new values into fresh `*.sops.yaml` files.

Secrets that the lab generated itself, such as a cluster's PKI, can't be
issued again; that cluster gets rebuilt.
