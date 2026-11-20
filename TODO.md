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
