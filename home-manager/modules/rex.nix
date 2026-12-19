{
  inputs,
  config,
  lib,
  ...
}:
{
  imports = [ inputs.rex.homeManagerModules.default ];
  options.dotfiles.rex = {
    enable = lib.mkEnableOption "Rex client";
  };
  config = lib.mkIf config.dotfiles.rex.enable {
    programs.rex = {
      enable = true;
      config = builtins.readFile ./rex.lua;
    };
  };
}
