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
  firewall = {
    tcp = evaluated.config.networking.firewall.allowedTCPPorts;
    udp = evaluated.config.networking.firewall.allowedUDPPorts;
    udpRanges = evaluated.config.networking.firewall.allowedUDPPortRanges;
  };
  websocket = {
    privatePort = evaluated.config.services.dutch-server.port;
    proxy = evaluated.config.services.nginx.virtualHosts."example.invalid".locations."/".proxyPass;
    upgrade = evaluated.config.services.nginx.virtualHosts."example.invalid".locations."/".proxyWebsockets;
    tls = evaluated.config.services.nginx.virtualHosts."example.invalid".forceSSL;
    acme = evaluated.config.services.nginx.virtualHosts."example.invalid".enableACME;
    contact = evaluated.config.security.acme.defaults.email;
    renewalTimers = builtins.filter (name: pkgs.lib.hasPrefix "acme-" name)
      (builtins.attrNames evaluated.config.systemd.timers);
    nginxStart = evaluated.config.systemd.services.nginx.serviceConfig.ExecStart;
  };
  sshEnabled = evaluated.config.services.openssh.enable;
  package = evaluated.config.services.dutch-server.package.drvPath;
}
