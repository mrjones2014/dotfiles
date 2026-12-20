{ pkgs, ... }: {
  home = {
    username = "mat";
    homeDirectory = "/home/mat";
    sessionVariables = {
      TERM = "xterm-256color";
      COLORTERM = "truecolor";
    };
    # This value determines the Home Manager release that your configuration is
    # compatible with. This helps avoid breakage when a new Home Manager release
    # introduces backwards incompatible changes.
    #
    # You should not change this value, even if you update Home Manager. If you do
    # want to update the value, then make sure to first check the Home Manager
    # release notes.
    stateVersion = "26.11";
    packages = [
      pkgs._7zip-zstd
      pkgs.mymcplus
    ];
  };
  dotfiles.headless = true;
  xdg.enable = true;
  imports = [
    ./shared.nix
  ];
  xdg.configFile."rex/init.lua".source = ../home-manager/modules/rex.lua;
}
