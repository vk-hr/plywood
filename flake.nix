{
  description = "Plywood — live-reloadable declarative theming for NixOS and Home Manager";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # Used only by checks. Users bring their own.
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      stylix,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          plywood = pkgs.callPackage ./nix/package.nix { };
        in
        {
          inherit plywood;
          default = plywood;
          docs = pkgs.callPackage ./nix/docs.nix { };
        }
      );

      apps = forAllSystems (
        pkgs:
        let
          pkg = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        in
        {
          default = {
            type = "app";
            program = "${pkg}/bin/plywood";
            meta = pkg.meta;
          };
        }
      );

      overlays.default = final: _prev: {
        plywood = final.callPackage ./nix/package.nix { };
      };

      homeManagerModules.default =
        { lib, pkgs, ... }:
        {
          imports = [ ./nix/home-module.nix ];
          programs.plywood.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.plywood;
        };

      nixosModules.default = ./nix/nixos-module.nix;

      lib = import ./nix/lib.nix { inherit (nixpkgs) lib; };

      checks = forAllSystems (pkgs: {
        plywood = self.packages.${pkgs.stdenv.hostPlatform.system}.plywood;
        docs = self.packages.${pkgs.stdenv.hostPlatform.system}.docs;
        home-module = import ./nix/tests/home-module.nix {
          inherit pkgs home-manager stylix;
          homeModule = self.homeManagerModules.default;
          plywood = self.packages.${pkgs.stdenv.hostPlatform.system}.plywood;
        };
        nixos-module = import ./nix/tests/nixos-module.nix {
          inherit
            pkgs
            nixpkgs
            home-manager
            stylix
            ;
          nixosModule = self.nixosModules.default;
          homeModule = self.homeManagerModules.default;
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          name = "plywood-dev";
          nativeBuildInputs = with pkgs; [
            rustc
            cargo
            clippy
            rustfmt
            rust-analyzer
            nixfmt
            oxfmt
            mdbook
            pre-commit
          ];
        };
      });
    };
}
