{ config, lib, ... }:

# Spotlight's Search Privacy list has no nix-darwin option. It lives in the
# Exclusions array of the Data volume's VolumeConfiguration.plist, which only
# root can read, and only when the process running activation has Full Disk
# Access. Entries are added, never removed: an excluded path that no longer
# exists is harmless.
let
  home = config.users.users.${config.system.primaryUser}.home;

  # Caches, backups, and browser profiles.
  excluded = map (p: "${home}/${p}") [
    "Library/Application Support/iMazing" # iOS backups, ~560k hashed files
    "Library/Application Support/Notion" # Electron cache
    "Library/Application Support/Claude" # Electron cache
    "Library/Application Support/net.imput.helium" # browser profile
  ];
in
{
  system.activationScripts.postActivation.text = ''
    plist=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist
    pb=/usr/libexec/PlistBuddy

    if ! $pb -c "Print" "$plist" >/dev/null 2>&1; then
      echo "[!] Spotlight: cannot read $plist; give the terminal Full Disk Access" >&2
    else
      $pb -c "Print :Exclusions" "$plist" >/dev/null 2>&1 \
        || $pb -c "Add :Exclusions array" "$plist"

      current=$($pb -c "Print :Exclusions" "$plist")
      added=0

      exclude() {
        if ! printf '%s\n' "$current" | grep -qxF "    $1"; then
          $pb -c "Add :Exclusions: string \"$1\"" "$plist"
          echo "[+] Spotlight: excluding $1"
          added=1
        fi
      }

      ${lib.concatMapStrings (p: "exclude ${lib.escapeShellArg p}\n") excluded}

      # mds keeps the list in memory; restart it so it rereads the file.
      if [ "$added" = 1 ]; then
        /usr/bin/killall mds >/dev/null 2>&1 || true
      fi
    fi
  '';
}
