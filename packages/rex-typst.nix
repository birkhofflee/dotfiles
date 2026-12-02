# rex-typst (https://github.com/CiaranMcDonnell/rex-typst): live Typst preview
# in a Rex pane, drawn with kitty graphics. The binary embeds the Typst
# compiler; the Lua module that adds the Rex actions is installed alongside it
# and linked into ~/.config/rex by home/modules/rex-typst.nix.
{
  lib,
  stdenv,
  rustPlatform,
  pkg-config,
  makeWrapper,
  openssl,
  src,
}:

rustPlatform.buildRustPackage {
  pname = "rex-typst";
  version = "0.1.0-unstable-${src.lastModifiedDate or "unknown"}";

  inherit src;
  cargoLock.lockFile = "${src}/Cargo.lock";

  # typst-kit's package downloader goes through native-tls, which is OpenSSL
  # on Linux and Security.framework on darwin.
  nativeBuildInputs = [ makeWrapper ] ++ lib.optionals stdenv.hostPlatform.isLinux [ pkg-config ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ openssl ];

  # rex-typst runs the bare `rex` CLI to find the editor's process and jump it.
  # The Lua module starts it from the login environment, and on macOS `rex`
  # lives in the Rex app bundle, which only interactive shells add to PATH.
  # Without it the editor is invisible: no Neovim link, no click-to-jump.
  # Rex exports the bundle's directory as REX_BIN_DIR to every block.
  postInstall = ''
    install -Dm644 rex/rex-typst.lua $out/share/rex-typst/rex-typst.lua
    wrapProgram $out/bin/rex-typst \
      --run 'if [ -n "''${REX_BIN_DIR:-}" ]; then PATH="$REX_BIN_DIR:$PATH"; fi'
  '';

  meta = {
    description = "Live Typst preview in a Rex pane";
    homepage = "https://github.com/CiaranMcDonnell/rex-typst";
    # No license file upstream.
    license = lib.licenses.unfree;
    mainProgram = "rex-typst";
    platforms = lib.platforms.unix;
  };
}
