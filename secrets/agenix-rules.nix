let
  inherit (import ../lib/keys.nix) ale nixos-desktop-01 nixos-server-01;
  myHosts = [
    ale
    nixos-desktop-01
  ];
in
# nixos-server-01 is configured from the Homelab repo, which keeps its service
# credentials as plain files under its own secrets/. It only needs mcp-env from
# here, so it is a recipient of nothing else.
{
  "tailscale-authkey.age" = {
    publicKeys = myHosts;
    armor = true;
  };
  "ssh-config.age" = {
    publicKeys = [
      ale
    ];
    armor = true;
  };
  "mcp-env.age" = {
    publicKeys = [
      ale
      nixos-server-01
    ];
    armor = true;
  };
}
