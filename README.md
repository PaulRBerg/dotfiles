# Dotfiles

[![Managed with chezmoi](https://img.shields.io/badge/managed%20with-chezmoi-18a303)](https://chezmoi.io)
![Platform](https://img.shields.io/badge/platform-macOS-555)

These macOS dotfiles configure Zsh, command-line tools, and a shell environment backed by 1Password.

The last macOS and Ubuntu setup lives on
[`archive/ubuntu-2026-10-05`](https://github.com/PaulRBerg/dotfiles/tree/archive/ubuntu-2026-10-05). `main` supports
macOS only.

## Setting Up a New Machine

### Prerequisites

1. Install Xcode Command Line Tools with `xcode-select --install` to get Git.
2. Install Homebrew and run its `brew shellenv` instructions in the current shell. [Homebrew](https://brew.sh)
3. Install the 1Password app and CLI with `brew install --cask 1password 1password-cli`. Sign in to the app and enable
   **Settings → Developer → Integrate with 1Password CLI** so `chezmoi apply` can render `onepasswordRead` templates.
4. Restore the passphrase-protected GitHub SSH key from your secure backup to `~/.ssh/github/key.pem`. Set its
   permissions with `chmod 600 ~/.ssh/github/key.pem`. Use HTTPS URLs if the private key is unavailable. The public key
   is tracked at `dot_ssh/github/key.pub`. Git uses the local key for GitHub authentication and SSH commit signing.
   Store its passphrase in the macOS login keychain once so `local.ssh-load-keychain`, installed in step 6, can load the
   key at login.

   ```sh
   /usr/bin/ssh-add --apple-use-keychain ~/.ssh/github/key.pem
   ```

   Apple's `ssh-add` stores the passphrase. Apple's SSH client supports `UseKeychain` in `~/.ssh/config`. The keychain
   entry lets the login agent load the key after reboot for non-interactive Git over SSH.

### Bootstrap

1. Install chezmoi and clone the source tree. The default location is `~/.local/share/chezmoi`.

   ```sh
   brew install chezmoi
   chezmoi init git@github.com:PaulRBerg/dotfiles.git
   ```

2. Install the Homebrew toolset from the source tree before applying. The apply hooks need tools such as `dutix`.

   ```sh
   bash "$(chezmoi source-path)/dot_setup/executable_install_brew_packages.sh"
   ```

3. Install Oh My Zsh at the XDG path used by `.zshrc`. The first apply installs the custom plugins.

   ```sh
   export ZSH="${XDG_DATA_HOME:-$HOME/.local/share}/oh-my-zsh"
   sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
   ```

4. Review the secret-backed and machine-specific files listed in the development instructions. Unlock 1Password and
   apply the source state. This also installs Bun if needed and provisions the shared Bun globals, including `prettier`
   and `nlx` from `@antfu/ni`. [Development instructions](AGENTS.md#1password-integration)

   ```sh
   export OP_ACCOUNT="${OP_ACCOUNT:-my.1password.com}"
   signin_output="$(op signin --account "$OP_ACCOUNT")" &&
     eval "$signin_output" &&
     op whoami --account "$OP_ACCOUNT" &&
     chezmoi apply
   ```

5. Open a new terminal to load the applied Zsh configuration. Install and select the default Node.js with `fnm`.
   `fnm_bump_node` also refreshes the Bun globals. The Prettier recipes use `nlx` with Node.js available on `PATH`.

   ```sh
   fnm_bump_node
   ```

6. Set up optional tools as needed.
   - Run `~/.setup/configure_macos_defaults.sh` to configure macOS defaults for the Dock, Finder, and input.
   - Run `brew install --cask iterm2` to install iTerm2. The first apply already writes the managed settings to its
     macOS preferences domain.
   - Install [RocketSim](https://apps.apple.com/app/id1504940162) from the Mac App Store for iOS Simulator testing.
   - Clone agent configs with `git clone git@github.com:PaulRBerg/dot-claude.git ~/.claude` and
     `git clone git@github.com:PaulRBerg/dot-agents.git ~/.agents`. Run `just install-catalog && just install-external`
     in `~/.agents` to install shared skills. Clone `git@github.com:PaulRBerg/agent-skills.git` to
     `~/projects/agent-skills`. Run `just toolkit::install-cli` there to build the `ai-*` CLIs used by the global agent
     instructions.
   - Run `atuin login` to sync shell history.
   - Run `git clone git@github.com:PaulRBerg/circadian.git ~/projects/circadian` for LaunchAgents and local HTTPS. Run
     `just install && just deploy` there. Run `caddy trust` once (sudo prompt) so browsers accept Caddy's local CA.

7. In the new shell, repeat the `op signin` and `op whoami` preflight from step 4. Then run `just doctor` from the
   source directory. Doctor checks required commands, PATH health, a dry-run apply, rendered template syntax, and lint.
   Keep any diagnostic output that contains rendered secrets private.

   ```sh
   cd "$(chezmoi source-path)" && just doctor
   ```

## Contributing

This is a personal dotfiles repository, but fixes and suggestions are welcome. See [`AGENTS.md`](AGENTS.md) for the
development workflow, commands, and conventions.

## License

Licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
