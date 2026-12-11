{ lib }:
platform:
builtins.concatLists (
  lib.mapAttrsToList (
    target: kind:
    let
      file = ../targets/${target}/${platform}.nix;
    in
    lib.optional (kind == "directory" && builtins.pathExists file) file
  ) (builtins.readDir ../targets)
)
