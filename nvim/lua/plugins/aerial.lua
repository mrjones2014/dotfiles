-- see https://github.com/jmbuhr/otter.nvim/issues/161#issuecomment-4364997480
---@type LazySpec
return {
  'stevearc/aerial.nvim',
  opts = function(_, opts)
    local default_backends = opts.backends or { 'lsp', 'treesitter', 'markdown', 'man' }
    if not vim.islist(default_backends) then
      default_backends = default_backends._ or { 'lsp', 'treesitter', 'markdown', 'man' }
    end

    opts.backends = {
      _ = default_backends,
      markdown = { 'treesitter', 'markdown' },
    }
  end,
}
