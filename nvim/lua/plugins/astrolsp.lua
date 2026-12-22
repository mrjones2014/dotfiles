---@type LazySpec
return {
  -- https://discord.com/channels/1546797889009881158/1562770773746126858/1562770773746126858
  -- Update to official types when available
  { 'donofriov/rex-luals', lazy = true },
  {
    'folke/lazydev.nvim',
    ft = 'lua',
    opts = {
      library = {
        { path = 'rex-luals/library', words = { 'rex%.' } },
      },
    },
  },
  { import = 'astrocommunity.recipes.picker-lsp-mappings' },
  {
    'AstroNvim/astrolsp',
    dependencies = {
      {
        'mrjones2014/codesettings.nvim',
        lazy = true,
        dev = true,
        cmd = 'Codesettings',
        ft = { 'json', 'jsonc', 'lua' },
      },
      'jmbuhr/otter.nvim',
    },
    ---@type AstroLSPOpts
    opts = {
      features = {
        inlay_hints = true,
        codelens = false,
      },
      config = {
        ['*'] = {
          before_init = function(_, config)
            require('codesettings').with_local_settings(config.name, config)
          end,
        },
      },
      -- list servers manually since I don't use mason/mason-lspconfig
      servers = {
        'ast_grep',
        'bashls',
        'clangd',
        'gopls',
        'graphql',
        'jsonls',
        'just',
        'lua_ls',
        'marksman',
        'nil_ls',
        'nixd',
        'tombi',
        'ts_ls',
        'yamlls',
      },
      mappings = {
        n = {
          -- AstroNvim puts signature help on gK and implementation on gI,
          -- which I don't prefer. Hover moves off of K (Neovim's LSP default)
          -- to gh so that K is free for mini.move (see plugins/mini-move.lua).
          gK = false,
          gh = {
            vim.lsp.buf.hover,
            desc = 'Show LSP hover menu',
            cond = vim.lsp.protocol.Methods.textDocument_hover,
          },
          gs = {
            vim.lsp.buf.signature_help,
            desc = 'Signature help',
            cond = vim.lsp.protocol.Methods.textDocument_signatureHelp,
          },
          gI = false,
          gi = {
            function()
              require('snacks.picker').lsp_implementations()
            end,
            desc = 'Implementation of current symbol',
            cond = vim.lsp.protocol.Methods.textDocument_implementation,
          },
        },
      },
    },
  },
}
