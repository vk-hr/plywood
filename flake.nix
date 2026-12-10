{
  description = "Plywood — live-reloadable declarative theming for NixOS and Home Manager";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs }:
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

      checks = forAllSystems (pkgs: {
        plywood = self.packages.${pkgs.stdenv.hostPlatform.system}.plywood;
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          name = "plywood-dev";
          nativeBuildInputs = with pkgs; [
            rustc
            cargo
            clippy
            rustfmt
            rust-analyzer
          ];
        };
      });
    };
}
