{
  programs.opencode = {
    enable = true;
    enableMcpIntegration = true;
    # OpenCode adds this key on launch if it is missing, replacing the
    # Home Manager symlink with a real file and blocking the next switch.
    settings.plugins = [ ];
    # llama.cpp on the WSL box (hosts/wsl/llama-server.nix), via tailscale
    # serve. The bearer token is that box's ~/.config/llama-server/api-key;
    # OpenCode expands `{env:VAR}` at launch.
    settings.provider.llama = {
      npm = "@ai-sdk/openai-compatible";
      name = "llama.cpp (WSL)";
      options = {
        baseURL = "https://llama.hippo-hexatonic.ts.net/v1";
        apiKey = "{env:LLAMA_API_KEY}";
      };
      models.qwen4-35b-a3b-uncensored = {
        name = "Qwen4 35B A3B Uncensored";
        tool_call = true;
        limit = {
          context = 65536;
          output = 8192;
        };
      };
    };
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
