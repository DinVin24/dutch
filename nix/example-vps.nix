# Import this alongside your INSTALLED host's hardware-configuration.nix.
# It is an application module, not a disk layout or a NixOS installer.
{ ... }:
{
  imports = [ ./module.nix ];

  services.dutch-server = {
    enable = true;
    minPlayers = 2;
    startDelay = 5;
    openFirewall = true;
  };
}
