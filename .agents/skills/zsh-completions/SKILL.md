---
argument-hint: <tool-name>
name: zsh-completions
description: Add custom zsh completions for a tool.
---

# Add Zsh Completions

Add or update completions for `$1` in the chezmoi source. Read `dot_zshrc` to check how Zsh discovers them.

1. For a manual completion, write `dot_config/prb/zfunc/_<tool>` with a `#compdef <tool>` header. `.zshrc` adds the
   applied `~/.config/prb/zfunc` directory to `fpath` before Oh My Zsh initializes completions.
2. For a CLI with a generator, find the command that prints its Zsh completion. If the tool is missing from
   `dot_setup/run_onchange_generate_zsh_completions.sh`, add one `generate <tool> <args>` line. For an existing tool,
   update its line if the syntax changed. The hook installs the result in `~/.zfunc`. If `HOMEBREW_PREFIX` points to the
   Homebrew installation and its packaged completion belongs to the active keg, the hook links to the stable
   `share/zsh/site-functions/_<tool>` entry. Otherwise it calls the CLI generator.
3. Follow the repository's [validation and scoped apply instructions](../../../AGENTS.md#applying-source-state). For a
   manual completion, check its syntax with `/bin/zsh -n`. For an edited hook, run `just shell-check` on the hook.
4. Verify discovery in a fresh `/bin/zsh` session with the usual startup configuration. Replace `<tool>` with the
   command name in the following check, then try Tab completion:

   ```sh
   /bin/zsh -ic '[[ -n ${_comps[$1]-} ]] && whence -v -- "${_comps[$1]}"' zsh '<tool>'
   ```

## Completion

Report the source file changed and the discovery check. Use the chezmoi-managed paths for completion files.
