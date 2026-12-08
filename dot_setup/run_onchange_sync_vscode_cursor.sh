#!/usr/bin/env bash
# Sync Cursor configuration to VSCode (VSCode is source of truth).
# shellcheck disable=SC2034

set -euo pipefail

readonly SCRIPT_NAME="${BASH_SOURCE[0]##*/}"

# run_onchange_ scripts execute from a temp dir, so source from the installed path
# shellcheck source=./lib/common.sh
source "$HOME/.setup/lib/common.sh"

# Base paths
VSCODE_USER="$HOME/Library/Application Support/Code/User"
CURSOR_USER="$HOME/Library/Application Support/Cursor/User"

# Config files to sync
CONFIG_FILES=(keybindings.json settings.json tasks.json)

for file in "${CONFIG_FILES[@]}"; do
  ensure_symlink "$CURSOR_USER/$file" "$VSCODE_USER/$file"
done
