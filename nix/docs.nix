# The mdBook under docs/, as a static site.
{
  lib,
  stdenvNoCC,
  mdbook,
}:
stdenvNoCC.mkDerivation {
  pname = "plywood-docs";
  version = (lib.importTOML ../Cargo.toml).workspace.package.version;
  src = lib.fileset.toSource {
    root = ../docs;
    fileset = ../docs;
  };
  nativeBuildInputs = [ mdbook ];
  buildPhase = ''
    runHook preBuild
    mdbook build --dest-dir "$out"
    runHook postBuild
  '';
  dontInstall = true;
}
