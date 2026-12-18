#!/bin/bash

set -e
SCRIPT_DIR=$(dirname "$(realpath "$0")")

if ! command -v chezmoi >/dev/null; then
  echo "chezmoi is required. Install it first or run linux-setup/install.sh." >&2
  exit 1
fi

config_file=$(chezmoi execute-template '{{ .chezmoi.configFile }}')
if [[ ! -e "$config_file" && ! -L "$config_file" ]]; then
  chezmoi init --source "$SCRIPT_DIR"
fi

bash "$SCRIPT_DIR/apply.sh"
echo "Next: install any private dotfiles profiles you use, then restart your terminal."
