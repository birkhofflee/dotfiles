{ config, pkgs, ... }:
let
  cfg = config.programs.claude-code;

  # Two-line status line: model/effort, cwd@host, git; then context and
  # rate-limit bars. Dependencies are pinned so every host renders the same.
  statusline = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = with pkgs; [
      coreutils
      git
      jq
    ];
    text = builtins.readFile ./statusline.sh;
  };
in
{
  programs.claude-code = {
    enable = true;

    # Managed in claude.ai
    enableMcpIntegration = false;

    # Merge `settings` into the existing settings.json at activation instead
    # of replacing it with a read-only store symlink: Claude Code writes to
    # that file itself (permissions, enabled plugins, /config).
    mutableSettings = true;

    settings.statusLine = {
      type = "command";
      command = "${cfg.configDir}/statusline.sh";
    };
  };

  # A stable path, so settings.json doesn't churn with every store hash.
  home.file."${cfg.configDir}/statusline.sh".source = "${statusline}/bin/claude-statusline";

  # skills: see agent-skills.nix
}
