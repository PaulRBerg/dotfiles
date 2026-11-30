---
argument-hint: <install-command>
disable-model-invocation: true
name: chezmoi-capture-install
user-invocable: true
description:
  Capture global dotfile changes made by a CLI installer into the chezmoi source, then commit. Use after an installer
  (curl pipe to sh, npm -g, brew, etc.) edits shell rc files or PATH. Pass the install command as the argument. The
  skill runs it and diffs what changed. It ports only the durable edits into the chezmoi source templates, confirms
  anything ambiguous, then commits.
---

# Capture Installer Changes

Run the full install command in `$ARGUMENTS` from the chezmoi source directory (`cd "$(chezmoi source-path)"`). Capture
its durable shell or configuration changes in source. Follow the repository's
[development instructions](../../../AGENTS.md) for validation, the commit and push, and scoped apply.

## 1. Record the Pre-Install State

- Create a private temporary directory with `umask 077` and `mktemp -d`. Keep the baseline and all installer logs and
  diffs there. Keep secret values and rendered templates out of tool output, chat, and Git.
- Record `chezmoi status` after the 1Password preflight. Use its paths to identify existing managed differences. Record
  live contents for managed and unmanaged targets the installer may touch, including `~/.zshenv`, `~/.zprofile`,
  `~/.zshrc`, `~/.bash_profile`, `~/.bashrc`, `~/.profile`, and `~/.config/fish/config.fish`. Include other installer
  destinations identified in its documentation.
- Save each existing entry's type and mode, with its file contents or symlink destination. If the installer may write
  through a symlink, snapshot its referent as well. Mark missing paths explicitly so additions and deletions are
  distinguishable from paths outside the baseline.

## 2. Run and Inspect the Installer

Run `$ARGUMENTS` exactly as given. Save stdout and stderr to the private directory. Use any reported paths and a fresh
`chezmoi status` to locate edits. Compare the before and after live states for the suspected installer targets. A source
versus target diff can include pre-existing drift. Keep comparisons private and report paths and behavior only.

Inspect any new path outside the baseline before touching it. If you cannot establish its pre-install state, ask the
user how to handle it. Limit source changes and cleanup to installer changes you can verify.

## 3. Capture Durable Changes

- Add PATH entries to [`dot_config/prb/path.sh`](../../../dot_config/prb/path.sh) using
  `prepend_path "$HOME/.tool/bin"`. Use the Cross-Machine or Homebrew and macOS apps section as appropriate. Use stable
  paths relative to `$HOME` or an existing tool prefix. Exclude absolute home paths, version-specific bin directories,
  and raw `export PATH=...` lines.
- For other startup edits, resolve the matching source with `chezmoi source-path <target>` and adapt the behavior to the
  existing shell module. This repository targets macOS.
- If the tool is already available through an existing PATH entry or version manager, omit its redundant shell edits
  from source.
- If an installer writes a secret, follow the repository's secrets policy. Commit only the reference, such as
  `onepasswordRead`, or the documented environment interpolation.

Before changing source, ask the user when an edit conflicts with existing configuration, contains secret values, pins a
version or absolute path, or has no clear source target. Get approval before using `chezmoi add <target>` for a new
file.

## 4. Reconcile Installer Edits

Reconcile only the verified installer delta in each affected live file when cleanup is needed. Preserve pre-existing
changes in managed and unmanaged files. When the current file still matches the post-install snapshot, you can use the
baseline to recover the previous entry. If anything else changed afterward, remove just the installer edits when they
are clearly distinguishable. Ask before deleting a file or performing other destructive or ambiguous cleanup. Avoid
`chezmoi apply --force` as a cleanup method.

## 5. Validate, Commit, and Apply

Run `just full-check`, the redacted Git secret scan, and the authenticated dry-run apply or diff. Keep preview output
private. If source changed, use `$commit` to commit the intended files and push as authorized by the repository.

Apply the changed source using the repository's [scope rules](../../../AGENTS.md#applying-source-state). Compare the
preview for any affected managed file with pre-existing drift against that file's baseline. If applying would overwrite
that drift, preserve the live file and ask before overwriting it. Remove private scratch data when it is no longer
needed.

## Completion

Report the captured changes, validation, commit, push, and apply results. Identify any unresolved installer edits.
