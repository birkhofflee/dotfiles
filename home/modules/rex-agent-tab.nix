# rex-agent-tab: cmd+t opens an agent pane beside a shell pane in Rex.
#
# Rex loads Lua modules from ~/.config/rex, so the module is linked there.
# Each host's init.lua loads it:
#
#   local ok, agent_tab = pcall(require, "agent-tab")
#   if ok then agent_tab.setup() end
#
# AlexMBP's init.lua is unmanaged, standalone hosts write theirs in
# lib/mkstandalonehome.nix, and the Homelab repo writes nixos-server-01's.
{ lib, pkgs, ... }:
let
  rex-agent-tab = pkgs.callPackage ../../packages/rex-agent-tab { };
in
{
  home.file.".local/bin/rex-agent-tab".source = lib.getExe rex-agent-tab;
  xdg.configFile."rex/agent-tab.lua".source = "${rex-agent-tab}/share/rex-agent-tab/agent-tab.lua";
}
