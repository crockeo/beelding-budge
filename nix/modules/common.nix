{ config, lib, ... }:
let
  cfg = config.programs.budge;
in
{
  options.programs.budge = {
    enable = lib.mkEnableOption "budge";

    package = lib.mkOption {
      type = lib.types.package;
    };

    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
    };
  };

  config = lib.mkIf cfg.enable {
    environment = {
      etc."budge/config.json".text = builtins.toJSON {
        private_key_path = config.services.beelding.privateKeyFile;
        inherit (config.services.beelding.settings) uds_path;
      };
      systemPackages = [ cfg.package ];
    };

    services.beelding.enable = true;
  };
}
