{ inputs, config, ... }: {
  imports = [ inputs.rex.nixosModules.default ];
  xdg.configFile."rex/init.lua".source = ../../home-manager/modules/rex.lua;
  services.rex.loginServer = {
    enable = true;
    accounts.${config.users.users.mat.name}.principals = [ "tailscale:mrjones2014@github" ];
    extraListen = [ "tailnet://:7297" ];
  };
}
