{
  config,
  lib,
  pkgs,
  ...
}:

# Spotlight's Search Privacy list has no nix-darwin option. It lives in the
# Exclusions array of the Data volume's VolumeConfiguration.plist, which only
# root can read, and only when the process running activation has Full Disk
# Access.
#
# Each generation records the paths it manages. On activation, paths the
# previous generation managed but this one does not are removed; paths added
# in System Settings are never touched.
let
  home = config.users.users.${config.system.primaryUser}.home;

  # Caches, backups, and browser profiles.
  excluded = map (p: "${home}/${p}") [
    "Library/Application Support/iMazing" # iOS backups, ~560k hashed files
    "Library/Application Support/Notion" # Electron cache
    "Library/Application Support/Claude" # Electron cache
    "Library/Application Support/net.imput.helium" # browser profile
  ];

  jq = lib.getExe pkgs.jq;
in
{
  system.systemBuilderCommands = ''
    echo ${lib.escapeShellArg (builtins.toJSON excluded)} > $out/spotlight-exclusions.json
  '';

  system.activationScripts.postActivation.text = ''
    plist=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist

    # /run/current-system still points at the previous generation here.
    old=/run/current-system/spotlight-exclusions.json
    new=$systemConfig/spotlight-exclusions.json

    if ! /usr/bin/plutil -p "$plist" >/dev/null 2>&1; then
      echo "[!] Spotlight: cannot read $plist; give the terminal Full Disk Access" >&2
    else
      current=$(/usr/bin/plutil -extract Exclusions json -o - "$plist" 2>/dev/null || echo '[]')
      current=$(${jq} -c . <<<"$current")

      updated=$(${jq} -c \
        --slurpfile old <(cat "$old" 2>/dev/null || echo '[]') \
        --slurpfile new "$new" \
        '(. - ($old[0] - $new[0])) + ($new[0] - .)' <<<"$current")

      if [ "$updated" != "$current" ]; then
        ${jq} -rn --argjson cur "$current" --argjson upd "$updated" \
          '(($upd - $cur)[] | "[+] Spotlight: excluding \(.)"),
           (($cur - $upd)[] | "[-] Spotlight: no longer excluding \(.)")'
        /usr/bin/plutil -replace Exclusions -json "$updated" "$plist"

        # mds keeps the list in memory; restart it so it rereads the file.
        /usr/bin/killall mds >/dev/null 2>&1 || true
      fi
    fi
  '';
}
