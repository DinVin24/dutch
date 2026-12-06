# Import once from the VPS's existing configuration.nix.
# That private configuration must supply services.dutch-server.domain and acmeEmail.
{ ... }:
{
  imports = [ ./module.nix ];
  services.dutch-server = {
    enable = true;
    package = (import ./default.nix { }).server;
  };
}
