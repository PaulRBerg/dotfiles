---
argument-hint: <tool-name>
name: chezmoi-add-tool
description: Add a new dependency to the macOS tool installation manifest
---

# Add a Homebrew Tool

Add `$1` to the macOS toolset. Read `dot_setup/lib/brew_packages.sh` and `dot_setup/executable_install_brew_packages.sh`
from the repository root.

1. Verify the package name and macOS availability in Homebrew. Choose `BREW_FORMULAE` for formulae or `BREW_CASKS` for
   casks.
2. Use the category headings in the chosen array to place the package. Insert it alphabetically within that category.
3. If the package needs a tap, add it alphabetically to `BREW_TAPS` in the manifest. If it needs symlinks or custom
   setup, add that step to the installer. Keep all package lists in the manifest.
4. Run `just shell-write` and `just shell-check` on the changed shell files. Include the installer if it changed. Check
   that the manifest and installer can provision the tool on a fresh Mac.

## Completion

Report the package, changed files, and validation results. State whether you installed the tool or configured the
installer for future runs.
