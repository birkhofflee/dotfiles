# terminal-browser (https://terminal-browser.sh): a Chromium browser rendered in
# a terminal pane. Inside Rex it splits and focuses panes through the rex CLI.
#
# Prebuilt, code-signed Electron bundle from upstream's installer. Version and
# hash come from https://terminal-browser.sh/install (the PLATFORMS table);
# bump both together. Don't use `terminal-browser upgrade`: it runs that
# installer, which puts a second copy in ~/.local/bin, ahead of this one.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "terminal-browser";
  version = "0.16.3";

  src = fetchurl {
    url = "https://terminal-browser.sh/install/dl/stable/v${finalAttrs.version}/terminal-browser-darwin-arm64.tar.gz";
    hash = "sha256-QuiUpBH1TKmlUjf2xlTJx6kPRZZv901NmzauDWCNvoc=";
  };

  # Stripping or patching any Mach-O in the bundle would invalidate its
  # signature, and the launcher already uses /bin/sh.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    # The tarball carries macOS xattrs as AppleDouble entries, which GNU tar
    # unpacks as ._* files. Inside the signed bundle they break its resource
    # seal and the kernel kills the binary at launch.
    find . -name '._*' -delete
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
    platforms = [ "aarch64-darwin" ];
    mainProgram = "terminal-browser";
  };
})
