{ config, lib, pkgs, ... }:
let
  cfg = config.services.dutch-server;
in
{
  options.services.dutch-server = {
    enable = lib.mkEnableOption "the authoritative Dutch WebSocket server";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "Dutch server package with its imported Godot resources.";
    };
    domain = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Public DNS hostname owned by the operator, without a scheme, port or path.";
    };
    acmeEmail = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Operator contact email for automatic ACME certificate issuance and renewal.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 9080;
      description = "Private WebSocket port. Godot binds only to 127.0.0.1; Nginx forwards to it.";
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
      description = "Open TCP 80/443 for ACME HTTP challenges and secure WebSockets.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
        message = "Dutch currently packages the x86_64-linux Godot engine.";
      }
      {
        assertion = cfg.domain != "" && builtins.match "[A-Za-z0-9][A-Za-z0-9.-]*" cfg.domain != null;
        message = "Set services.dutch-server.domain to your public DNS hostname before activation.";
      }
      {
        assertion = builtins.match "[^[:space:]@]+@[^[:space:]@]+" cfg.acmeEmail != null;
        message = "Set services.dutch-server.acmeEmail to the operator's contact email.";
      }
      {
        assertion = cfg.port != 80 && cfg.port != 443;
        message = "The private Godot port must differ from Nginx's public HTTP/HTTPS ports.";
      }
    ];

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ 80 443 ];

    # NixOS manages certificate issuance, renewal timers and Nginx reloads.
    security.acme = {
      acceptTerms = true;
      defaults.email = cfg.acmeEmail;
    };
    services.nginx = {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      virtualHosts = lib.mkIf (cfg.domain != "") {
        "${cfg.domain}" = {
          forceSSL = true;
          enableACME = true;
          locations."/" = {
            proxyPass = "http://127.0.0.1:${toString cfg.port}";
            proxyWebsockets = true;
            extraConfig = ''
              proxy_read_timeout 3600s;
              proxy_send_timeout 3600s;
              proxy_buffering off;
            '';
          };
        };
      };
    };

    systemd.services.dutch-server = {
      description = "Dutch authoritative WebSocket game server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      startLimitIntervalSec = 0;
      environment = {
        DUTCH_PORT = toString cfg.port;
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
