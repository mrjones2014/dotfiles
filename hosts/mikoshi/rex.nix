{ inputs, ... }: {
  imports = [ inputs.rex.nixosModules.default ];
  services.rex.loginServer = {
    enable = true;
    accounts.mat.principals = [ "tailscale:mrjones2014@github" ];
    tailscaleServe.enable = true;
  };
}
