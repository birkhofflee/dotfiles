# Shared MCP servers, consumed by Claude Code and OpenCode via enableMcpIntegration.
#
# Each client uses its own variable syntax for auth headers. The tokens live in
# secrets/mcp-env.age (agenix), decrypted to ~/.config/mcp/secrets.env on AlexMBP
# and exported by zsh.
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

  # Claude Code expands `${VAR}` in .mcp.json at launch
  programs.claude-code.mcpServers.github = {
    url = githubUrl;
    headers.Authorization = "Bearer \${GITHUB_MCP_PAT}";
  };

  # OpenCode expands `{env:VAR}` in opencode.json at launch
  programs.opencode.settings.mcp.github = {
    type = "remote";
    url = githubUrl;
    headers.Authorization = "Bearer {env:GITHUB_MCP_PAT}";
  };

  programs.zsh.initContent = ''
    # MCP auth tokens (agenix, see secrets/mcp-env.age)
    [[ -f "$HOME/.config/mcp/secrets.env" ]] && source "$HOME/.config/mcp/secrets.env"
  '';
}
