# rex-agent-tab: starts the coding agent in the agent pane of the Rex tab that
# cmd+t opens (action `agent_tab`, from agent-tab.lua, installed alongside and
# linked into ~/.config/rex by home/modules/rex-agent-tab.nix). It runs the
# first agent with quota left (Claude, then Codex, else OpenCode), or a login
# shell when offline. A single binary, so it works without python3 on PATH.
{ lib, rustPlatform }:

rustPlatform.buildRustPackage {
  pname = "rex-agent-tab";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;

  postInstall = ''
    mkdir -p $out/share/rex-agent-tab
    cp ${./agent-tab.lua} $out/share/rex-agent-tab/agent-tab.lua
  '';

  meta = {
    description = "Launch the first Claude/Codex/OpenCode agent with quota left in a Rex pane";
    mainProgram = "rex-agent-tab";
    platforms = lib.platforms.unix;
  };
}
