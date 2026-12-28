{ config, lib, ... }:
let
  cfg = config.programs.budge;
in
{
  imports = [ ./common.nix ];

  config = lib.mkIf cfg.enable {
    users.groups.beelding.members = cfg.users;
  };
}
