{
  programs.opencode = {
    enable = true;
    enableMcpIntegration = true;
    # OpenCode adds this key on launch if it is missing, replacing the
    # Home Manager symlink with a real file and blocking the next switch.
    settings.plugins = [ ];
    cli = {
      theme.name = "catppuccin-macchiato";
      animations = true;
      session = {
        scrollbar = false;
        tps = true;
        sidebar = "hide";
      };
      tabs.mode = "off";
    };
  };
}
