# Development Instructions

Maintain macOS on `main`. Both chezmoi init and apply reject other platforms. Ubuntu support is frozen on
`archive/ubuntu-2026-10-05`.

## Commands and Validation

Run recipes from the source directory (`cd "$(chezmoi source-path)"`). `chezmoi cd` opens a subshell there. Run
`just --list` for current recipes and aliases. Each recipe looks up its own tools on `PATH`. The Prettier recipes use
`nlx`, installed by the Bun globals manifest, and require Node.js. ShellCheck analyzes Bash scripts. Use `zsh -n` to
check Zsh syntax. shfmt checks both dialects and shell templates. The [bootstrap instructions](README.md#bootstrap)
cover provisioning.

### Checks Before Committing

Run all checks locally on macOS. This repository has no CI. Fix findings in the files you changed.

- Run `just full-check` for Prettier, plist validation, ShellCheck, shfmt, TOML formatting, and regression tests.
- Run `gitleaks git --redact --no-banner --no-color` to scan the repository and history for secrets.
- After the [1Password preflight](#1password-integration), preview the apply with `chezmoi apply --dry-run --verbose` or
  `chezmoi diff`. Keep secret-backed output private.

## Applying Source State

Apply source-state changes after pushing. Count only files eligible under `.chezmoiignore.tmpl`.

- For one to three eligible files, run `chezmoi apply --source-path <path>...` from the source directory.
- For more than three, run `chezmoi apply`.
- If no changed file is eligible, skip the apply.

`--source-path` takes paths such as `dot_config/prb/agents.sh`. Without that flag, `chezmoi apply` and `chezmoi diff`
take target paths such as `~/.config/prb/agents.sh`. Use `chezmoi source-path <target>` to map targets to sources. For
chezmoi syntax and entry types, consult `chezmoi help <command>` or the
[chezmoi reference](https://www.chezmoi.io/reference/).

## Shell Startup

1. `~/.zshenv` sets XDG defaults, prepends `~/.local/bin`, and loads the applied `env_keys.sh` for agent shells.
2. `~/.zshrc` loads `env_core.sh` before `path.sh`. `path.sh` builds `PATH`, including `~/.config/prb/bin`, `~/.setup`,
   and the macOS paths.
3. `~/.zshrc` loads `agents.sh`, `aliases.sh`, `web3.sh`, `functions.sh`, `gh.sh`, `env_session.sh`, and `hooks.sh` in
   that order from `~/.config/prb`. The plain `env_session.sh` also sources `env_keys.sh`.
4. Oh My Zsh initializes its `fnm` and `fzf` plugins. The `fzf` plugin needs a controlling terminal. Zoxide, Atuin, and
   Starship initialize after Oh My Zsh.

`~/.config/prb/load_env.sh` remains a compatibility wrapper for manual sourcing. Shell functions and Git aliases use
macOS `pbcopy` and `pbpaste`.

## Provisioning and App Settings

- [`dot_setup/lib/brew_packages.sh`](dot_setup/lib/brew_packages.sh) owns the Homebrew package lists. Keep the installer
  thin and follow the [Homebrew package skill](.agents/skills/chezmoi-add-tool/SKILL.md) for categories and special
  cases.
- [`dot_setup/lib/bun_packages.sh`](dot_setup/lib/bun_packages.sh) owns the Bun globals shared by first apply and
  `~/.setup/node.sh`.
- [`.chezmoidata.yaml`](.chezmoidata.yaml) owns the shared package release cooldown and JS exceptions.
  [`dot_config/uv/dot_python-version`](dot_config/uv/dot_python-version) pins the default Python for uv.

For apps that rewrite their settings, track only the preferences to enforce in an overlay. Merge the overlay into the
live settings during apply and let the overlay win for those keys. Keep the live settings untracked.

[`dot_config/iterm2/managed.plist`](dot_config/iterm2/managed.plist) owns the iTerm2 overlay. The
[apply hook](dot_setup/run_onchange_setup_iterm2.sh.tmpl) uses
[`executable_merge_iterm2_prefs.py`](dot_setup/executable_merge_iterm2_prefs.py) to merge it into the global
`com.googlecode.iterm2` defaults domain. Keep custom-folder loading disabled. The live
`dot_config/iterm2/com.googlecode.iterm2.plist` is excluded in `.chezmoiignore.tmpl`.

### LaunchAgents and Local HTTPS

`~/projects/circadian` (`PaulRBerg/circadian`) owns all `local.*` LaunchAgents, the Caddyfile for named `*.localhost`
apps, and the dashboard at `https://circadian.localhost`. Follow its `AGENTS.md` and use its `just deploy` to install
plists. This repo provisions supporting tools (`caddy`, `smartmontools`, Bun) and shell modules (`env_core.sh`,
`path.sh`, `functions/dev.sh`). Keep LaunchAgents and `run_onchange` launchctl hooks in the owning repo.

## 1Password Integration

Use `onepasswordRead` references in [`dot_config/prb/env_keys.sh.tmpl`](dot_config/prb/env_keys.sh.tmpl). The
[chezmoi config template](.chezmoi.toml.tmpl) uses account mode with `prompt = false`. Enable CLI integration under
**1Password → Settings → Developer**. If authentication prompts unexpectedly, check the desktop app integration and
unlock state first.

Before direct commands that load 1Password data, including `op read`, `op item get`, `chezmoi execute-template`,
`chezmoi diff`, and `chezmoi apply`, unlock 1Password and authenticate in the same shell:

```sh
export OP_ACCOUNT="${OP_ACCOUNT:-my.1password.com}"
signin_output="$(op signin --account "$OP_ACCOUNT")" &&
  eval "$signin_output" &&
  op whoami --account "$OP_ACCOUNT"
```

Proceed only after the preflight succeeds. `just apply` handles its own sign-in. If `op signin` returns a session token,
it applies to the current shell and expires after inactivity. Keep tokens and `op signin` out of shell startup files.

Before a first apply on a new machine, review `dot_config/prb/env_keys.sh.tmpl` and the machine-specific paths in
`dot_config/prb/aliases/locations.sh`, `dot_config/prb/path.sh`, `dot_config/prb/agents.sh`, and
`dot_config/prb/web3.sh`.

## Secrets

- Never commit raw secrets or rendered secret-backed templates. This includes `OP_SESSION`, `OP_SERVICE_ACCOUNT_TOKEN`,
  SSH and GPG private keys, npm and GitHub tokens, API keys, wallet keys, and recovery phrases.
- Store secrets in 1Password. Commit only `onepasswordRead` references, runtime keychain reads, or documented
  environment interpolation and setup commands.
- Redact values from scans and diagnostic output. Keep rendered templates and any diffs, traces, logs, or findings that
  include secrets out of chat and Git.
- If a secret may have been exposed, revoke or rotate it first. Then remove it from the working tree and history as
  needed and rerun `gitleaks git --redact --no-banner --no-color`.

## Code Style

- Run `just shell-write <files>` and `just shell-check <files>` on changed shell files. Linewise recipes use
  `bash -euo pipefail`. Pass an executable on `PATH` to `gum spin --`. Its subprocess cannot access shell functions.
- Use `.sh` or `.sh.tmpl` for standalone shell scripts. Preserve extensionless entry points with chezmoi `symlink_*`
  files. Keep conventional startup and Zsh completion filenames. Use Go templates for machine data and secrets.
- Name shell functions in `snake_case`. Keep ZLE widgets in the `*-widget` form.
- Format Markdown and YAML with Prettier and wrap prose at 120 columns.

## Contribution Workflow

- Commit and push directly to `main` with the global `$commit` workflow after local validation. Stage only the files you
  edited. Pushes are authorized for this repository. Apply afterward using the scope rules above.
- `just sync` is reserved for the user because it stages the entire shared worktree.
- Claude Code reads `AGENTS.md` directly. Do not add a `CLAUDE.md`.
