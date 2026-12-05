# Import once from the VPS's existing configuration.nix.
{ ... }:
{
  imports = [ ./module.nix ];
  services.dutch-server = {
    enable = true;
    package = (import ./default.nix { }).server;
  };
}
