#!/usr/bin/env zsh

# `llm.zsh` provides helpers around the llm CLI. Sourced by home/modules/llm.nix.

# Wrapper around https://github.com/simonw/llm
# Plugins are packaged together with Nix (see home/modules/llm.nix)
# with_llm comes from op.zsh, which only desktop hosts load. Elsewhere, llm uses
# its own stored keys (`llm keys set`).
function _llm {
  if (( $+functions[with_llm] )); then
    with_llm command llm "$@"
  else
    command llm "$@"
  fi
}

# Render the Markdown output with glow (https://github.com/charmbracelet/glow)
# This has no streaming support (have to wait until the model finishes generating)
function llm {
  _llm "$@" | glow -
}

# Use `llm` to generate a conventional commit draft using cached diff
function aic {
  echo "Working..."

  git commit -F <(git diff --cached | llm -s "Write a commit message in the Conventional Commits format. Use the structure:
  <type>(<optional scope>): <short description>

  <optional body>

  <optional footer>

  Example types: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert
  Optionally, include a body for more details in bullet points.
  Optionally, in the footer, use BREAKING CHANGE: followed by a detailed explanation of the breaking change.

  Just return the commit message, do not include any other text.") -e
}

