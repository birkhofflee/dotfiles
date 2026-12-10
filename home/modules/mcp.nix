# Shared MCP servers, consumed by Claude Code and OpenCode via enableMcpIntegration.
#
# Each client uses its own variable syntax for auth headers. The tokens live in
# secrets/mcp-env.age (agenix), decrypted to ~/.config/mcp/secrets.env on AlexMBP
# and nixos-server-01 (wired up in the Homelab repo), and exported by zsh.
{ lib, pkgs, ... }:
let
  githubUrl = "https://api.githubcopilot.com/mcp";
in
{
  programs.mcp = {
    enable = true;

    servers = {
      exa.url = "https://mcp.exa.ai/mcp";
      alphaxiv.url = "https://api.alphaxiv.org/mcp/v1";
      consensus.url = "https://mcp.consensus.app/mcp";
      # Local stdio server: NixOS/Home Manager/nix-darwin option and package lookup
      nixos.command = lib.getExe pkgs.mcp-nixos;
    };
  };

  # OpenCode expands `{env:VAR}` in opencode.json at launch
  programs.opencode.settings.mcp.github = {
    type = "remote";
    url = githubUrl;
    headers.Authorization = "Bearer {env:GITHUB_MCP_PAT}";
  };

  # Tencent Cloud web search. Claude Code has its own user-scoped entry in
  # ~/.claude.json, reading the same variable.
  programs.opencode.settings.mcp.yuanbao-websearch-mcp = {
    type = "remote";
    url = "https://api.wsa.cloud.tencent.com/Mcp";
    headers.Authorization = "Bearer {env:WSA_API_KEY}";
  };

  programs.zsh.initContent = ''
    # MCP auth tokens (agenix, see secrets/mcp-env.age)
    [[ -f "$HOME/.config/mcp/secrets.env" ]] && source "$HOME/.config/mcp/secrets.env"
  '';
}
