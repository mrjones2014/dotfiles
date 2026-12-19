{
  description = "My dotfiles managed with nix as a flake";
  inputs = {
    flake-utils.url = "github:numtide/flake-utils";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    catppuccin-palette = {
      url = "github:catppuccin/palette";
      flake = false;
    };
    vpn-confinement.url = "github:Maroka-chan/VPN-Confinement";
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix-rekey = {
      url = "github:oddlama/agenix-rekey";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        treefmt-nix.follows = "treefmt-nix";
        pre-commit-hooks.inputs.flake-compat.follows = "agenix-rekey/flake-compat";
      };
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    jj-gh = {
      url = "github:mrjones2014/jj-gh/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake/beta";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      flake-utils,
      treefmt-nix,
      nix-darwin,
      home-manager,
      agenix,
      agenix-rekey,
      ...
    }:
    let
      myLib = import ./lib {
        inherit nixpkgs;
        inherit agenix;
        inherit home-manager;
        inherit nix-darwin;
        inherit inputs;
      };
      inherit (myLib) mkHost;
      inherit (myLib) mkDarwinHost;
    in
    {
      nixosConfigurations = {
        mikoshi = mkHost {
          name = "mikoshi";
          homePath = ./home-manager/server.nix;
        };
      };
      darwinConfigurations = {
        corpo = mkDarwinHost {
          name = "corpo";
        };
        edgerunner = mkDarwinHost {
          name = "edgerunner";
        };
      };
      agenix-rekey = agenix-rekey.configure {
        userFlake = self;
        inherit (self) nixosConfigurations;
        collectHomeManagerConfigurations = false;
      };
    }
    // flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-darwin" ] (
      system:
      let
        inherit (nixpkgs) lib;
        pkgs = nixpkgs.legacyPackages.${system};
        checksForConfigs =
          configs: extract:
          lib.attrsets.filterAttrs (_: p: p.system == system) (lib.attrsets.mapAttrs (_: extract) configs);
        treefmtEval = treefmt-nix.lib.evalModule pkgs ./treefmt.nix;
        formatter = treefmtEval.config.build.wrapper;
        inherit ((import ./pkgs { inherit pkgs inputs; })) agenix-edit;
      in
      {
        packages.book = pkgs.callPackage ./docs { };
        packages.agenix-edit = agenix-edit;

        inherit formatter;
        checks =
          (checksForConfigs self.nixosConfigurations (c: c.config.system.build.toplevel))
          // (checksForConfigs self.darwinConfigurations (c: c.system))
          // {
            formatting = treefmtEval.config.build.check self;
            lint-nix = pkgs.callPackage ./checks/lint-nix.nix { inherit pkgs self; };
            lint-lua = pkgs.callPackage ./checks/lint-lua.nix { inherit pkgs self; };
            nix-flake-inputs = pkgs.callPackage ./checks/flake-inputs.nix { };
            tailscale-nginx = pkgs.callPackage ./checks/tailscale-nginx.nix {
              config = self.nixosConfigurations.mikoshi.config;
            };
          };

        devShells = {
          default = pkgs.mkShell {
            packages = [
              formatter
              pkgs.mdbook
              pkgs.age
              agenix-rekey.packages.${system}.default
              agenix-edit
            ];
          };
          ci = pkgs.mkShell {
            packages = [
              pkgs.nix-eval-jobs
              pkgs.nix-fast-build
            ];
          };
        };
      }
    );
}
