# terminal-browser (https://terminal-browser.sh): a Chromium browser rendered in
# a terminal pane. Inside Rex it splits and focuses panes through the rex CLI.
#
# Prebuilt Electron bundles from upstream's installer. Version and hashes come
# from https://terminal-browser.sh/install (the PLATFORMS table); bump them
# together. Don't use `terminal-browser upgrade`: it runs that installer, which
# puts a second copy in ~/.local/bin, ahead of this one.
{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  nspr,
  nss,
  pango,
  systemd,
  stdenv,
}:

let
  inherit (stdenvNoCC.hostPlatform) isLinux system;

  sources = {
    aarch64-darwin = {
      target = "darwin-arm64";
      hash = "sha256-QuiUpBH1TKmlUjf2xlTJx6kPRZZv901NmzauDWCNvoc=";
    };
    x86_64-linux = {
      target = "linux-x64";
      hash = "sha256-tmGZ9H7BiwCkdCPMgJXcBomOrtDE8keiUs/OdjiOoVE=";
    };
  };
  source = sources.${system} or (throw "terminal-browser: unsupported system ${system}");
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "terminal-browser";
  version = "0.16.3";

  src = fetchurl {
    url = "https://terminal-browser.sh/install/dl/stable/v${finalAttrs.version}/terminal-browser-${source.target}.tar.gz";
    inherit (source) hash;
  };

  # Darwin: stripping or patching any Mach-O in the bundle would invalidate
  # its signature, and the launcher already uses /bin/sh. Linux needs fixup
  # for autoPatchelf and the launcher's shebang.
  dontFixup = !isLinux;

  nativeBuildInputs = lib.optionals isLinux [ autoPatchelfHook ];

  # Electron's own link-time dependencies, as in nixpkgs' electron-bin.
  buildInputs = lib.optionals isLinux [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libdrm
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    stdenv.cc.cc.lib
  ];

  # dlopen()ed at runtime, so autoPatchelf can't see them.
  runtimeDependencies = lib.optionals isLinux [
    libGL
    (lib.getLib systemd)
  ];

  installPhase = ''
    runHook preInstall
    # The darwin tarball carries macOS xattrs as AppleDouble entries, which GNU
    # tar unpacks as ._* files. Inside the signed bundle they break its
    # resource seal and the kernel kills the binary at launch.
    find . -name '._*' -delete
    # chrome-sandbox only works setuid root, which the store can't hold;
    # without it Chromium sandboxes with user namespaces instead.
    rm -f electron/chrome-sandbox
    mkdir -p $out/share/terminal-browser $out/bin
    cp -R . $out/share/terminal-browser
    # The launcher resolves symlinks to find its dist root.
    ln -s $out/share/terminal-browser/bin/terminal-browser $out/bin/terminal-browser
    runHook postInstall
  '';

  meta = {
    description = "Browser that runs inside your terminal";
    homepage = "https://terminal-browser.sh";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames sources;
    mainProgram = "terminal-browser";
  };
})
