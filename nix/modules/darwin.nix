{ config, lib, ... }:
let
  cfg = config.programs.budge;
in
{
  imports = [ ./common.nix ];

  config = {
    programs.budge.users = lib.mkOptionDefault [ config.system.primaryUser ];

    users.groups._beelding = lib.mkIf cfg.enable {
      members = cfg.users;
    };
  };
}
