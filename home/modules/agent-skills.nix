# Agent Skills, pinned by flake.lock and installed with agent-skills-nix.
#
# Targets use the `link` structure, so home.file adds one symlink per skill and
# the directories stay shared. The tree structures rsync --delete the whole
# destination, which would remove Rex's stub (`rex skill setup` owns
# */skills/rex), terminal-browser's self-linked */skills/terminal-browser
# and home-manager's plugins in .claude/skills.
#
# ~/.agents/skills is read by Codex, OpenCode, Cursor and Gemini CLI; Claude
# Code only reads ~/.claude/skills.
{ inputs, pkgs, ... }:
let
  sourceInSkills = input: {
    inherit input;
    subdir = "skills";
  };

  # The paper-search skill expects this CLI on PATH. Bump alongside the
  # paper-search-mcp input.
  paper-search = pkgs.writeShellScriptBin "paper-search" ''
    exec ${pkgs.uv}/bin/uvx --from paper-search-mcp==0.1.4 paper-search "$@"
  '';
in
{
  # Imported here rather than by each host, so every consumer of the shared home
  # base (mkSystem, standalone WSL, the Homelab and Proxy repos) gets the option.
  imports = [ inputs.agent-skills.homeManagerModules.default ];

  home.packages = [ paper-search ];

  # Installed as a plugin, not through agent-skills: its skills read shared/ and
  # scripts/ at the repo root, and its commands, agents and hooks are wired by
  # the plugin manifest.
  #
  # Linked directly rather than through programs.claude-code.plugins, which wraps
  # the plugin in a directory of per-entry symlinks. Claude Code then skips every
  # skill in the manifest with "Path escapes plugin directory", because each one
  # resolves outside that wrapper. Can move back once this is fixed:
  # https://github.com/nix-community/home-manager/issues/9906
  home.file.".claude/skills/academic-research-skills".source = inputs.academic-research-skills;

  programs.agent-skills = {
    enable = true;

    sources = {
      emil = sourceInSkills "emil-skills";
      cloudflare = sourceInSkills "cloudflare-skills";
      hallmark = sourceInSkills "hallmark-skills";
      vocabulary = sourceInSkills "vocabulary-skills";
      find-skills = sourceInSkills "find-skills";
      mattpocock = sourceInSkills "mattpocock-skills";
      tw-formal-writing = sourceInSkills "tw-formal-writing-skills";
      security-audit = sourceInSkills "security-audit-skill";
      modern-web-guidance = sourceInSkills "modern-web-guidance-skills";
      ponytail = sourceInSkills "ponytail-skill";
      chrome-cdp = sourceInSkills "chrome-cdp-skill";
      diagram-design = sourceInSkills "diagram-design-skill";
      make-interfaces-feel-better = sourceInSkills "make-interfaces-feel-better-skill";
      paper-search.input = "paper-search-mcp";
      humanlayer = {
        input = "humanlayer-skills";
        subdir = "plugins";
      };
      specification-website = {
        input = "specification-website-skill";
        subdir = "public/.well-known/agent-skills";
      };
      # Skills written in this repo, one directory per skill.
      local.path = ./agent-skills;
    };

    skills.enableAll = [
      "emil"
      "cloudflare"
      "hallmark"
      "vocabulary"
    ];

    skills.enable = [
      "tw-formal-writing" # Imbad0202/tw-formal-writing
      "security-audit" # cloudflare/security-audit-skill
      # GoogleChrome/modern-web-guidance; its chrome-extensions skill is left out.
      "modern-web-guidance"
      "ponytail"
      # The installed style guide is read-only; brand it with a saved profile in
      # ~/.diagram-design/profiles and a project .diagram-design marker instead.
      "diagram-design"
      "make-interfaces-feel-better"
      "specification-website" # jdevalk/specification.website
      "chrome-cdp" # birkhofflee/chrome-cdp-skill (fork with Helium support); runs cdp.mjs with node
    ];

    skills.explicit = {
      # Upstream installs with `npx skills add`, which bypasses this module.
      find-skills = {
        from = "find-skills";
        transform =
          { original, ... }:
          original
          + ''

            ## Installing skills on this machine

            This overrides every install instruction above. Skills here are managed by Nix, so never run `npx skills add` or `npx skills update`. `npx skills find` is still fine for searching.

            To install a skill, edit `home/modules/agent-skills.nix` in the dotfiles repo (`~/.config/dotfiles` on AlexMBP):

            1. Add the repository to `flake.nix` as an input with `flake = false`.
            2. Declare it under `programs.agent-skills.sources`.
            3. Select the skill with `skills.enable`, or `skills.explicit` if it is nested below the source root.
            4. Ask the user to run `just switch`, which needs their sudo password.
          '';
      };
      research = {
        from = "mattpocock";
        path = "engineering/research";
      };
      paper-search = {
        from = "paper-search";
        path = "claude-code";
      };
      show-me = {
        from = "humanlayer";
        path = "show-me/skills/show-me";
      };
      improve-claude-md = {
        from = "humanlayer";
        path = "improve-claude-md/skills/improve-claude-md";
        transform = { original, ... }: builtins.replaceStrings [ "CLAUDE.md" ] [ "AGENTS.md" ] original;
      };
      bro.from = "local";
    };

    targets = {
      claude = {
        enable = true;
        dest = ".claude/skills";
        structure = "link";
      };
      agents = {
        enable = true;
        dest = ".agents/skills";
        structure = "link";
      };
    };
  };
}
