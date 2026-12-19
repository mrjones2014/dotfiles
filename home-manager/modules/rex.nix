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
      config = /* lua */ ''
          local function is_vim(ctx)
          local proc = rex.block.call('com.superlogical.terminal', 'process', { block_id = ctx.block_id })
          local fg = proc and proc.foreground
          if not fg then
            return false
          end
          -- `name` is not always the executable's name, so check `argv0` too
          for _, s in ipairs({ fg.name or "", (fg.argv0 or ""):match('[^/]*$') }) do
            if s:match('^n?vim') then
              return true
            end
          end
          return false
        end

        for key, direction in pairs({ h = 'left', j = 'down', k = 'up', l = 'right' }) do
          rex.bind('cmd+' .. key, 'pane.split', { direction = direction })
          rex.bind('ctrl+' .. key, function(ctx)
            if is_vim(ctx) then
              return false
            end
            rex.session.focus_direction({ direction = direction })
            return true
          end)
        end
      '';
    };
  };
}
