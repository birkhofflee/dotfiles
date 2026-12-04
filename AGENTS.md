# Working in this repository

Start at the affected output in `flake.nix` and follow its imports before
editing. The flake defines macOS, NixOS, and standalone Home Manager
configurations; check which ones share the module you are changing.

- Add shared user modules explicitly in `home/default.nix`. Put host-specific
  user settings in `hosts/<host>/home.nix` and system settings under `hosts/<host>/`.
- For agent skills, follow `home/modules/agent-skills.nix`. Use the declarative
  configuration rather than `npx skills add`; keep link targets so activation
  preserves skills installed alongside them.
- Before removing or renaming flake inputs, overlays, or shared modules, check
  the downstream Homelab and Proxy repositories. Local checks do not cover them.
  Homelab owns `nixos-server-01`, the remote builder used here.
- When changing substituters, keep `flake.nix` and `lib/caches.nix` in sync:
  remote builds use the remote daemon's settings. When adding packages from
  the private `secrets` input, extend `PRIVATE_PATHS` in `justfile` so their
  store paths stay out of public Cachix pushes.

Use `nix develop` for project tools and `just --list` to discover recipes.
For Nix changes, run `just lint` and evaluate or build the affected output.
Read the recipe in `justfile` before switching, deploying, or pushing a cache.
