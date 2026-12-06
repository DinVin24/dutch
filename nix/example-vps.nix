# Import this alongside your INSTALLED host's hardware-configuration.nix.
# Evaluation example only. Replace the reserved hostname/email before activation.
# It is an application module, not a disk layout or a NixOS installer.
{ ... }:
{
  imports = [ ./module.nix ];

  services.dutch-server = {
    enable = true;
    domain = "example.invalid";
    acmeEmail = "operator@example.invalid";
    minPlayers = 2;
    startDelay = 5;
    openFirewall = true;
  };
}
