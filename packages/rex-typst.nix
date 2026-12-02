# rex-typst (https://github.com/CiaranMcDonnell/rex-typst): live Typst preview
# in a Rex pane, drawn with kitty graphics. The binary embeds the Typst
# compiler; the Lua module that adds the Rex actions is installed alongside it
# and linked into ~/.config/rex by home/modules/rex-typst.nix.
{
  lib,
  stdenv,
  rustPlatform,
  pkg-config,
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
  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ pkg-config ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ openssl ];

  postInstall = ''
    install -Dm644 rex/rex-typst.lua $out/share/rex-typst/rex-typst.lua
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
