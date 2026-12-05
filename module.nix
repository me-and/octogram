{
  lib,
  config,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.services.octogram;

  octogram = import ./. { inherit pkgs; };

  # Like the NixOS utils version, but without quoting things that don't need
  # it.
  escapeSystemdExecArg =
    arg:
    let
      s =
        if lib.isPath arg then
          "${arg}"
        else if lib.isString arg then
          arg
        else if lib.isInt arg || lib.isFloat arg || lib.isDerivation arg then
          toString arg
        else
          throw "escapeSystemdExecArg only allows strings, paths, numbers and derivations";
    in
    if (builtins.match "[!&()*+,./0-9:<=>?@A-Z^_`a-z{|}~-]+" s == null) then
      utils.escapeSystemdExecArg s
    else
      s;
in
{
  options.services.octogram = {
    enable = lib.mkEnableOption "Octogram Octopus Agile -> Telegram price notifications";
    package = lib.mkOption {
      default = octogram;
      description = "The Octogram package to use";
      type = lib.types.package;
    };
    configFile = lib.mkOption {
      description = ''
        Path to the Octogram configuration file.  This will contain both
        Octopus and Telegram API keys, so almost certainly shouldn't be added
        to the Nix store.
      '';
      example = lib.mdLiteral "config.sops.templates.octogram-conf.path";
    };
    powerDown = {
      onCalendar = lib.mkOption {
        description = ''
          Systemd time OnCalener value(s) for the Octogram check for "Power
          Down" sessions.
        '';
        default = "0/2:00";
        type = with lib.types; either singleLineStr (listOf singleLineStr);
      };
      randomizedOffset = lib.mkOption {
        description = "Systemd timer RandomizedOffsetSec value to run Octogram.";
        default = "2h";
        type = lib.types.nullOr lib.types.singleLineStr;
      };
      accuracy = lib.mkOption {
        description = "Systemd timer AccuracySec value to run Octogram.";
        default = "15min";
        type = lib.types.nullOr lib.types.singleLineStr;
      };
    };
    agilePrices = {
      onCalendar = lib.mkOption {
        description = ''
          Systemd time OnCalener value(s) for the Octogram check for "Power
          Down" sessions.
        '';
        default = "16..23:00";
        type = with lib.types; either singleLineStr (listOf singleLineStr);
      };
      randomizedOffset = lib.mkOption {
        description = "Systemd timer RandomizedOffsetSec value to run Octogram.";
        default = "1h";
        type = lib.types.nullOr lib.types.singleLineStr;
      };
      accuracy = lib.mkOption {
        description = "Systemd timer AccuracySec value to run Octogram.";
        default = "15min";
        type = lib.types.nullOr lib.types.singleLineStr;
      };
    };
    wheelOfFortune = {
      onCalendar = lib.mkOption {
        description = "Systemd timer OnCalendar value to run Octogram.";
        default = "monthly";
        type = with lib.types; either singleLineStr (listOf singleLineStr);
      };
      randomizedOffset = lib.mkOption {
        description = "Systemd timer RandomizedOffsetSec value to run Octogram.";
        default = "28d";
        type = lib.types.nullOr lib.types.singleLineStr;
      };
      accuracy = lib.mkOption {
        description = "Systemd timer AccuracySec value to run Octogram.";
        default = "24h";
        type = lib.types.nullOr lib.types.singleLineStr;
      };
    };
  };

  config =
    let
      mkService =
        { description, execStart }:
        {
          inherit description;
          wants = [ "network-online.service" ];
          after = [ "network-online.service" ];
          serviceConfig = {
            ExecStart = execStart;
            Type = "oneshot";
            DynamicUser = true;
            StateDirectory = "octogram";
            CapabilityBoundingSet = "";
            NoNewPrivileges = true;
            PrivateDevices = true;
            PrivateTmp = true;
            ProtectControlGroups = true;
            ProtectHome = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            ProtectSystem = "strict";
            # AF_UNIX is required for DNS resolution via systemd-resolved
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
            ];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            SystemCallArchitectures = "native";
            SystemCallFilter = [ "@system-service" ];
            LoadCredential = "octogram.conf:${cfg.configFile}";
          };
        };

      mkTimer =
        {
          description,
          onCalendar,
          accuracy,
          randomizedOffset,
        }:
        {
          inherit description;
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = onCalendar;
            Persistent = true;
          }
          // lib.optionalAttrs (accuracy != null) {
            AccuracySec = accuracy;
          }
          // lib.optionalAttrs (randomizedOffset != null) {
            RandomizedOffsetSec = randomizedOffset;
          };
        };
    in
    lib.mkIf cfg.enable {
      systemd.services = {
        octogram-prices = mkService {
          description = "Report upcoming cheap Octopus Agile prices";
          execStart = "${escapeSystemdExecArg (lib.getExe cfg.package)} --config \"\${CREDENTIALS_DIRECTORY}\"/octogram.conf --cache-file \"\${STATE_DIRECTORY}\"/last_reported.json --agile-prices";
        };
        octogram-power-down = mkService {
          description = "Sign up for upcoming Octopus Power Down sessions";
          execStart = "${escapeSystemdExecArg (lib.getExe cfg.package)} --config \"\${CREDENTIALS_DIRECTORY}\"/octogram.conf --cache-file \"\${STATE_DIRECTORY}\"/last_reported.json --power-down";
        };
        octogram-fortune = mkService {
          description = "Spin the Octopus Wheel of Fortune";
          execStart = "${escapeSystemdExecArg (lib.getExe cfg.package)} --config \"\${CREDENTIALS_DIRECTORY}\"/octogram.conf --cache-file \"\${STATE_DIRECTORY}\"/last_reported.json --wheel-of-fortune";
        };
      };
      systemd.timers = {
        octogram-prices = mkTimer {
          description = "Regularly report upcoming cheap Octopus Agile prices";
          inherit (cfg.agilePrices) onCalendar randomizedOffset accuracy;
        };
        octogram-power-down = mkTimer {
          description = "Regularly sign up for upcoming Octopus Power Down sessions";
          inherit (cfg.powerDown) onCalendar randomizedOffset accuracy;
        };
        octogram-fortune = mkTimer {
          description = "Regularly spin the Octopus Wheel of Fortune";
          inherit (cfg.wheelOfFortune) onCalendar randomizedOffset accuracy;
        };
      };
    };
}
