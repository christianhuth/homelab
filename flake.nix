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
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            age # key pairs for SOPS
            age-plugin-yubikey # the age key lives on the YubiKey (PIV), not on disk
            ansible
            sops # secrets in the repo, encrypted for the age keys in .sops.yaml
          ];
        };
      });
    };
}
