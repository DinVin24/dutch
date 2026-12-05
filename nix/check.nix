{ pkgs ? import (import ./nixpkgs.nix) { } }:
let
  evaluated = import (pkgs.path + "/nixos/lib/eval-config.nix") {
    system = "x86_64-linux";
    modules = [
      ./example-vps.nix
      ./host-policy.nix
      {
        # Evaluation only; this does not build, boot, or install a host.
        boot.isContainer = true;
        system.stateVersion = "26.11";
        fileSystems."/" = { device = "none"; fsType = "tmpfs"; };
      }
    ];
  };
in
{
  failedAssertions = map (a: a.message) (builtins.filter (a: !a.assertion) evaluated.config.assertions);
  unit = evaluated.config.systemd.units."dutch-server.service".text;
  firewall = evaluated.config.networking.firewall.allowedUDPPortRanges;
  package = evaluated.config.services.dutch-server.package.drvPath;
}
