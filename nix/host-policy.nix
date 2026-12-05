# Optional policy for the dedicated game VM. Import it from the private host
# configuration, alongside hardware, boot settings and authorized public keys.
{ config, lib, pkgs, ... }:
{
  imports = [ ./module.nix ];
  time.timeZone = "UTC";

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      MaxAuthTries = 3;
      LoginGraceTime = 30;
    };
  };
  networking.firewall.enable = true;
  services.qemuGuest.enable = true;
  services.fstrim.enable = true;

  # Keep logs on disk, but prevent them from consuming the game VM's disk.
  services.journald.settings.Journal = {
    Storage = "persistent";
    SystemMaxUse = "200M";
    RuntimeMaxUse = "50M";
    SystemKeepFree = "1G";
    MaxRetentionSec = "14d";
  };

  # A small VM should fetch binary substitutes and build one job at a time.
  nix.settings = {
    max-jobs = 1;
    cores = 1;
    auto-optimise-store = true;
    allowed-users = [ "root" "@wheel" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "zstd";
  };
  boot.tmp.cleanOnBoot = true;

  systemd.services.dutch-server = lib.mkIf config.services.dutch-server.enable {
    serviceConfig = {
      MemoryHigh = "256M";
      MemoryMax = "768M";
      TasksMax = 256;
    };
  };

  environment.systemPackages = with pkgs; [ gitMinimal curl ripgrep htop ];
}
