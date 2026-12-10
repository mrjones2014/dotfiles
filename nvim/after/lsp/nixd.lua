---@type vim.lsp.Config
return {
  root_markers = { 'flake.nix', 'default.nix', '.git' },
  ---@type lsp.nixd
  settings = {
    nixd = {
      options = {
        nixos = {
          expr = string.format(
            '(builtins.getFlake ("git+file://" + toString %s/git/dotfiles/.)).nixosConfigurations."mikoshi".options',
            vim.env.HOME
          ),
        },
        home_manager = {
          expr = string.format(
            '(builtins.getFlake ("git+file://" + toString %s/git/dotfiles/.)).nixosConfigurations."mikoshi".options.home-manager.users.type.getSubOptions []',
            vim.env.HOME
          ),
        },
        nix_darwin = {
          expr = string.format(
            '(builtins.getFlake ("git+file://" + toString %s/git/dotfiles/.)).darwinConfigurations."edgerunner".options',
            vim.env.HOME
          ),
        },
      },
    },
  },
}
