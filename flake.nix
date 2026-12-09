{
  description = "Tools for the homelab's IaC";

  # Same channel as my nix-config, so the tools match what the laptops are running.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      # Loaded by direnv (.envrc) when entering the repo, or by `nix develop`.
      devShells = forAllSystems (
        pkgs:
        let
          # Talos tools, to try them side by side (platforms/talos): the
          # projects' release binaries, checked against their own checksums.
          # nixpkgs has none of them in a current version. Linux x86_64 only
          # until one of them is picked.
          releaseBinary =
            { pname, version, url, hash }:
            pkgs.stdenvNoCC.mkDerivation {
              inherit pname version;
              src = pkgs.fetchurl { inherit url hash; };
              dontUnpack = true;
              nativeBuildInputs = [ pkgs.installShellFiles ];
              installPhase = ''
                mkdir -p $out/bin
                case "$src" in
                  *.tar.gz) tar -xzf "$src" && install -Dm755 "$(find . -type f -name ${pname} | head -n 1)" $out/bin/${pname} ;;
                  *) install -Dm755 "$src" $out/bin/${pname} ;;
                esac
                # bash completion, which bash-completion picks up through the
                # dev shell's XDG_DATA_DIRS on the first Tab, like kubectl's
                installShellCompletion --cmd ${pname} --bash <(HOME=$TMPDIR $out/bin/${pname} completion bash)
              '';
            };
          talosTools = pkgs.lib.optionals (pkgs.stdenv.hostPlatform.system == "x86_64-linux") [
            (releaseBinary {
              pname = "talosctl";
              version = "1.14.7";
              url = "https://github.com/siderolabs/talos/releases/download/v1.14.7/talosctl-linux-amd64";
              hash = "sha256-gj3rhuINefCNAAsmbmPkv/x3LugDZM5AW61WWbys+xg=";
            })
            (releaseBinary {
              pname = "topf";
              version = "0.6.2";
              url = "https://github.com/postfinance/topf/releases/download/v0.6.2/topf_linux_amd64.tar.gz";
              hash = "sha256-eT3IfJemVF/XPbgsNVgwZkTZ5pFAEPJjbRRwz1UnJAU=";
            })
            (releaseBinary {
              pname = "talm";
              version = "0.36.0";
              url = "https://github.com/cozystack/talm/releases/download/v0.36.0/talm-linux-amd64.tar.gz";
              hash = "sha256-X6aPadSHdhuXIF9Gv3NvpUsNGKeAf1idpKFZQ1x8zsM=";
            })
            (releaseBinary {
              pname = "talstomize";
              version = "1.0.4";
              url = "https://github.com/mirceanton/talstomize/releases/download/v1.0.4/talstomize_linux_amd64.tar.gz";
              hash = "sha256-8fZJfC73QTAgtso1xwACePh5mv2F9CKIGEAgnMCvOlA=";
            })
          ];

          # Sets the JetKVMs' certificates (playbooks/jetkvm-certs.yml) through
          # their JSON-RPC API. A small project without releases and not in
          # nixpkgs, so built from a fixed commit.
          jetkvm-cli = pkgs.buildGoModule {
            pname = "jetkvm-cli";
            version = "0-unstable-2026-08-08";
            src = pkgs.fetchFromGitHub {
              owner = "ehrlich-b";
              repo = "jetkvm-cli";
              rev = "d7278d0750aed468484290b35f4fcb6a91271f3f";
              hash = "sha256-bBA53CcHk+0P4jig0qP/PsVc1EporUMOuG8RlwsoWcE=";
            };
            vendorHash = "sha256-j16xDDfsJZ2awXB6Yr6Wpvx7A4feEJ6216TgzgKG5r0=";
            subPackages = [ "cmd/jetkvm" ];
          };
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              age # key pairs for SOPS
              age-plugin-yubikey # the age key lives on the YubiKey (PIV), not on disk
              # Ansible plus the Python libraries its modules need on this machine.
              # The collections come from ansible/requirements.yml instead.
              (python3.withPackages (ps: [
                ps.ansible-core
                ps.bcrypt # AdGuard Home's password hash
                ps.cryptography # community.crypto: keys, CSRs, Let's Encrypt
                ps.librouteros # community.routeros' modules for the RouterOS API
                ps.paramiko # SSH to the MikroTiks (network_cli, file upload)
              ]))
              sops # secrets in the repo, encrypted for the age keys in .sops.yaml
              jetkvm-cli # `jetkvm`, the JetKVMs' API
              # talos-operator (platforms/talos/talos-operator): a throwaway
              # Kubernetes cluster in Docker to run it from, and the clients
              kind
              kubectl
              kubernetes-helm
              jq
              kubeseal # Sealed Secrets (gitops/): secrets sealed for a cluster's controller
              yq-go # edits YAML in place, e.g. gitops/bootstrap/seal-cloudflare-token.sh
            ]
            ++ talosTools;

            shellHook = ''
              repo="$(git rev-parse --show-toplevel)"

              # ansible.cfg lives in ansible/. This makes it apply from anywhere
              # in the repo, not only when running Ansible from that directory.
              export ANSIBLE_CONFIG="$repo/ansible/ansible.cfg"

              # talosctl talks to pep, the only Talos cluster so far. Its
              # talosconfig comes from platforms/talos/talos-operator/get-configs.sh.
              export TALOSCONFIG="$HOME/.talos/configs/homelab/pep.yaml"

              # Where kubeseal finds the Sealed Secrets controller in every
              # cluster (gitops/apps/baseline/sealed-secrets). The cluster
              # itself comes from --kubeconfig.
              export SEALED_SECRETS_CONTROLLER_NAME=sealed-secrets
              export SEALED_SECRETS_CONTROLLER_NAMESPACE=sealed-secrets

              # The collections come from ansible/requirements.yml. Reinstall them
              # whenever that file differs from the last install, which the
              # checksum next to them records. Otherwise nothing runs (and no
              # network is needed). Starting from an empty directory keeps
              # collections dropped from requirements.yml from lingering.
              if ! (cd "$repo/ansible" && sha256sum --status -c collections/.requirements.sha256 2>/dev/null); then
                echo "Installing the Ansible collections from ansible/requirements.yml" >&2
                rm -rf "$repo/ansible/collections/ansible_collections"
                if (cd "$repo/ansible" && ansible-galaxy collection install -r requirements.yml >&2); then
                  (cd "$repo/ansible" && sha256sum requirements.yml > collections/.requirements.sha256)
                fi
              fi
            '';
          };
        }
      );
    };
}
