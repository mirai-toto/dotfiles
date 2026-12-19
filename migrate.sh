#!/bin/bash
# Migrate artifacts left by older dotfiles installs.
set -e

SCRIPT_DIR=$(dirname "$(realpath "$0")")
changed=false

migrate_legacy_chezmoi_config() {
  local config_file config_contents
  config_file=$(chezmoi execute-template '{{ .chezmoi.configFile }}')
  if [[ "$config_file" != *.toml || -L "$config_file" || ! -f "$config_file" ]]; then
    return 0
  fi

  config_contents=$(<"$config_file")
  case "$config_contents" in
    *$'\n'*$'\n'*) return 0 ;;
    '[chezmoi]'$'\n''  sourceDir = "'*'"')
      chezmoi init --source "$SCRIPT_DIR"
      echo "Migrated the legacy chezmoi config: $config_file"
      changed=true
      ;;
  esac
}

remove_legacy_homebrew_init() {
  local profile="$HOME/.profile"
  local legacy_line='eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"'
  if [ -f "$profile" ] && [ ! -L "$profile" ] && grep -Fxq -- "$legacy_line" "$profile"; then
    sed -i '\|^eval "\$(/home/linuxbrew/\.linuxbrew/bin/brew shellenv)"$|d' "$profile"
    echo "Removed the old Homebrew initialization from $profile"
    changed=true
  fi
}

for old_dir in dot_claude dot_config/ai dot_config/opencode dot_config dot_local/share/glab-failed-logs dot_local/share dot_local; do
  source_dir="$SCRIPT_DIR/$old_dir"
  if [ -d "$source_dir" ]; then
    rmdir -- "$source_dir"
    echo "Removed obsolete empty directory: $old_dir"
    changed=true
  fi
done

migrate_legacy_chezmoi_config
remove_legacy_homebrew_init
if [ "$changed" = false ]; then
  echo "No migration needed."
fi
