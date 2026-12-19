local dirs = {
  h = 'left',
  j = 'down',
  k = 'up',
  l = 'right',
}

local function mappings()
  local keymaps = {}
  for key, dir in pairs(dirs) do
    keymaps[('<A-%s>'):format(key)] = {
      function()
        require('smart-splits')[('resize_%s'):format(dir)]()
      end,
      desc = ('Resize split %s'):format(dir),
    }
    keymaps[('<leader><leader>%s'):format(key)] = {
      function()
        require('smart-splits')[('swap_buf_%s'):format(dir)]()
      end,
      desc = ('Swap buffer %s'):format(dir),
    }
  end
  return keymaps
end

---@type LazySpec
return {
  {
    'mrjones2014/smart-splits.nvim',
    dependencies = {
      { 'smart-splits-nvim/backend-tmux', main = 'smart-splits-backend-tmux', dev = true },
      { 'rawnly/smart-splits-backend-rex' },
    },
    dev = true,
    lazy = false,
    opts = {
      mux = { backend = { 'smart-splits-backend-rex', 'smart-splits-backend-tmux' } },
      swap = { move_cursor = true },
      diagnostic = { enabled = true },
    },
    specs = {
      {
        'AstroNvim/astrocore',
        ---@type AstroCoreOpts
        opts = {
          -- the rest of the mappings are predefined in the AstroNvim defaults
          mappings = {
            n = mappings(),
          },
        },
      },
    },
  },
}
