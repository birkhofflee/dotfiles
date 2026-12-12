# Paid aiforui.dev skills (Emil Kowalski), kept in the private secrets repo
# under agent-skills/aiforui. Refresh them by re-fetching with the install
# token and committing the files there; the token itself is never stored.
#
# Linked with home.file rather than through programs.agent-skills: that module
# copies every source into a store path named agent-skills-source, which the
# public Cachix push can't tell apart from the public skills. A store path of
# our own named aiforui-skills is filtered out by PRIVATE_PATHS in justfile.
#
# Does nothing when the pinned secrets revision has no skills yet, as with the
# Homelab repo, which reads secrets from a mirror that may lag behind.
{ inputs, lib, ... }:
let
  src = "${inputs.secrets}/agent-skills/aiforui";
  skills = builtins.path {
    name = "aiforui-skills";
    path = src;
  };
  names = lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir skills));
  linkInto =
    dest:
    lib.genAttrs' names (name: {
      name = "${dest}/${name}";
      value.source = "${skills}/${name}";
    });
in
lib.mkIf (builtins.pathExists src) {
  home.file = linkInto ".claude/skills" // linkInto ".agents/skills";

  # The free emil-skills repo is an older subset of this set (animate here is
  # emil-animate there, emil-design-eng shares its name). Keep only the two
  # skills with no paid counterpart, so nothing collides or shows up twice.
  programs.agent-skills.sources.emil.filter.nameRegex = "animation-performance|write-swift";
}
