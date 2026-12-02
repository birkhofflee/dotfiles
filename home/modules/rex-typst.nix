# rex-typst: live Typst preview in a Rex pane beside the editor.
#
# Rex loads Lua modules from ~/.config/rex, so the module is linked there.
# init.lua is left to each host, on whichever machine runs the Rex server. On
# AlexMBP it stays unmanaged, because `leaf rex install` edits it, and loads the
# module through pcall so it survives a host without this one; the Homelab repo
# writes nixos-server-01's. Either way it needs:
#
#   require("rex-typst").setup{ bin = "<path to rex-typst>" }
#
# No key is bound; run the actions from the command palette (under Typst) or
# with `rex do typst_toggle`.
{ pkgs, ... }:
{
  home.packages = [ pkgs.rex-typst ];

  xdg.configFile."rex/rex-typst.lua".source = "${pkgs.rex-typst}/share/rex-typst/rex-typst.lua";
}
