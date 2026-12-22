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
    programs.rex.enable = true;
    xdg.configFile.rex.source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/git/dotfiles/home-manager/modules/rex";
  };
}
