# macOS home config for AlexMBP.
# Imports the shared home base and adds macOS-specific programs, packages,
# session paths, and activation scripts.

{
  lib,
  config,
  ...
}:

{
  imports = [
    ../../home
    ../../home/modules/1password.nix
    ../../home/modules/ghostty.nix
    ../../home/modules/mergiraf.nix
    ../../home/modules/rex-typst.nix
    ./packages/user-packages.nix
  ];

  # The one host with a ~/.config/dotfiles checkout: link LazyVim to it so
  # lazy.nvim's lockfile updates land in git.
  dotfiles.neovim.mutableConfig = true;

  # Expressions like $HOME are expanded by the shell.
  # However, since expressions like ~ or * are escaped,
  # they will end up in the PATH verbatim.
  #
  # `tv path` is useful to inspect the binaries in PATHs.
  # @see https://nix-community.github.io/home-manager/options.xhtml#opt-home.sessionPath
  home.sessionPath = [
    # Rust
    "${config.home.homeDirectory}/.cargo/bin"
    # Go
    "${config.home.sessionVariables.GOPATH}/bin"
    # uv tool
    "${config.home.homeDirectory}/.local/bin"
    # macOS-specific paths

    # Homebrew (env vars are hardcoded in zsh.nix profileExtra for performance)
    "/opt/homebrew/bin"
    "/opt/homebrew/sbin"
    # Apple
    "/Library/Apple/usr/bin"
    # Wireshark
    "/Applications/Wireshark.app/Contents/MacOS"
  ];

  # Out of ~/go; the dot keeps the module cache out of Spotlight.
  home.sessionVariables.GOPATH = "${config.home.homeDirectory}/Developer/.go";

  home.activation = {
    "revealHomeLibraryDirectory" = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      /usr/bin/chflags nohidden "$HOME/Library"
    '';

    "activateUserSettings" = lib.hm.dag.entryAfter [ "revealHomeLibraryDirectory" ] ''
      /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

      for app in \
        "Activity Monitor" \
        "cfprefsd" \
        "ControlStrip" \
        "Dock" \
        "Photos" \
        "replayd" \
        "SystemUIServer" \
        "TextInputMenuAgent" \
        "WindowManager"; do
        /usr/bin/killall "''${app}" &> /dev/null && echo "[+] Killed ''${app}" || true
      done
    '';
  };
}
