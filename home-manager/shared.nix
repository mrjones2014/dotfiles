{ config, ... }:
{
  home = {
    preferXdgDirectories = true;
    sessionVariables = {
      MANPAGER = "nvim -c 'Man!' -o -";
      PAGER = "less -FRX";
    };
  };
  programs = {
    nh = {
      enable = true;
      flake = "${config.home.homeDirectory}/git/dotfiles/";
      clean = {
        enable = true;
        extraArgs = "--keep 3";
      };
    };
    # Direnv integration for flakes
    direnv = {
      enable = true;
      config.hide_env_diff = true;
      nix-direnv.enable = true;
    };
  };

  dotfiles.rex.enable = !config.dotfiles.work;
  imports = [
    (import ../nix/nix-conf.nix { isHomeManager = true; })
    ./modules
    ./components/theme.nix
    ./components/fish.nix
    ./components/fzf.nix
    ./components/nvim.nix
    ./components/ssh.nix
    ./components/tide.nix
    ./components/tmux.nix
    ./components/vcs
  ];
}
