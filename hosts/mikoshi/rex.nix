{ inputs, config, ... }: {
  imports = [ inputs.rex.nixosModules.default ];
  services.rex.loginServer = {
    enable = true;
    accounts.${config.users.users.mat.name}.principals = [ "tailscale:mrjones2014@github" ];
    extraListen = [ "tailnet://:7297" ];
  };
}
