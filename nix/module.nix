{ config, lib, pkgs, ... }:
let
  cfg = config.services.dutch-server;
in
{
  options.services.dutch-server = {
    enable = lib.mkEnableOption "the authoritative Dutch WebRTC server";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "Dutch server package with its imported Godot resources.";
    };
    signalingUrl = lib.mkOption {
      type = lib.types.str;
      default = "wss://dutch-signaling.onrender.com";
      description = "Signaling endpoint; existing game builds require the Render endpoint.";
    };
    minPlayers = lib.mkOption {
      type = lib.types.ints.between 2 4;
      default = 2;
      description = "Number of registered humans required before the start countdown.";
    };
    startDelay = lib.mkOption {
      type = lib.types.ints.between 0 300;
      default = 5;
      description = "Lobby countdown in seconds, allowing up to four humans to join.";
    };
    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Allow UDP 1024-65535 for the bundled WebRTC extension's dynamically
        allocated ICE sockets. This extension cannot restrict its port range.
        No inbound TCP game or signaling listener is required.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [ {
      assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
      message = "Dutch currently packages the existing x86_64-linux WebRTC extension and engine.";
    } ];

    networking.firewall.allowedUDPPortRanges = lib.mkIf cfg.openFirewall [
      { from = 1024; to = 65535; }
    ];

    systemd.services.dutch-server = {
      description = "Dutch authoritative WebRTC game server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      startLimitIntervalSec = 0;
      environment = {
        DUTCH_SIGNALING_URL = cfg.signalingUrl;
        DUTCH_MIN_PLAYERS = toString cfg.minPlayers;
        DUTCH_START_DELAY = toString cfg.startDelay;
        HOME = "/var/lib/dutch-server";
        XDG_DATA_HOME = "/var/lib/dutch-server";
        XDG_CONFIG_HOME = "/var/lib/dutch-server/config";
        XDG_CACHE_HOME = "/var/lib/dutch-server/cache";
      };
      serviceConfig = {
        ExecStart = lib.getExe cfg.package;
        DynamicUser = true;
        User = "dutch-server";
        StateDirectory = "dutch-server";
        WorkingDirectory = "/var/lib/dutch-server";
        Restart = "always";
        RestartSec = 15;
        TimeoutStopSec = 15;
        UMask = "0077";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictNamespaces = true;
        LockPersonality = true;
        CapabilityBoundingSet = "";
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" "AF_NETLINK" ];
      };
    };
  };
}
