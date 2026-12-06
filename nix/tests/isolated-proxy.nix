{ source }:
let
  pkgs = import (import (source + "/nix/nixpkgs.nix")) { system = "x86_64-linux"; };
  evaluated = import (pkgs.path + "/nixos/lib/eval-config.nix") {
    system = "x86_64-linux";
    modules = [
      (source + "/nix/module.nix")
      {
        services.dutch-server = {
          enable = true;
          domain = "localhost";
          acmeEmail = "operator@example.invalid";
          port = 29080;
        };
        boot.isContainer = true;
        system.stateVersion = "26.11";
        fileSystems."/" = { device = "none"; fsType = "tmpfs"; };
      }
    ];
  };
  start = evaluated.config.systemd.services.nginx.serviceConfig.ExecStart;
  generated = builtins.head (builtins.match ".* -c '([^']+)'.*" start);
in {
  server = pkgs.callPackage (source + "/nix/package.nix") {};
  tools = pkgs.symlinkJoin {
    name = "dutch-isolated-proxy-tools";
    paths = [ pkgs.nginx pkgs.openssl pkgs.curl ];
  };
  nginxConfig = pkgs.runCommand "dutch-generated-nginx.conf" { configDependency = start; } ''
    cp ${generated} $out
  '';
}
