{
  lib,
  rustPlatform,
  makeWrapper,
  procps,
  dconf,
  coreutils,
}:
rustPlatform.buildRustPackage {
  pname = "plywood";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../Cargo.toml
      ../Cargo.lock
      ../crates
      ../targets
    ];
  };

  cargoLock.lockFile = ../Cargo.lock;

  nativeBuildInputs = [ makeWrapper ];

  # Reload actions call `pkill`, `dconf`, and `touch`.
  postInstall = ''
    wrapProgram "$out/bin/plywood" --prefix PATH : "${
      lib.makeBinPath [
        procps
        dconf
        coreutils
      ]
    }"
  '';

  meta = {
    description = "Live theming daemon and CLI for NixOS and Home Manager";
    homepage = "https://github.com/vk-hr/plywood";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "plywood";
  };
}
