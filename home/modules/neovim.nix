{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.dotfiles.neovim.mutableConfig = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Link ~/.config/nvim to the repo checkout at ~/.config/dotfiles, so
      lazy.nvim can write lazy-lock.json / lazyvim.json back into git. Enable
      only on hosts that actually have that checkout (AlexMBP); everywhere
      else (deployed remotely, or applied from a `github:` ref) the symlink
      would dangle. When off, the config is a read-only store copy and
      lazy.lua keeps the lockfile in stdpath("data").
    '';
  };

  config = {
    home.packages = [
      # Plain package rather than programs.neovim: that module writes its own
      # ~/.config/nvim/init.lua, which would collide with the LazyVim symlink below
      (pkgs.neovim.override {
        withPython3 = false;
        withRuby = false;
      })
      pkgs.tree-sitter # Needed by LazyVim's nvim-treesitter to build parsers

      # Tools LazyVim's lang.nix extra shells out to (nil_ls is already installed)
      pkgs.statix # nvim-lint linter
      pkgs.nixfmt # conform.nvim formatter
    ];

    home.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };

    # LazyVim config
    xdg.configFile."nvim".source =
      if config.dotfiles.neovim.mutableConfig then
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/dotfiles/home/modules/lazyvim"
      else
        ./lazyvim;
  };
}
