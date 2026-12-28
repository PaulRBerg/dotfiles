#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
}

write_executable() {
  local destination="$1"
  shift

  printf '%s\n' "$@" >"$destination"
  chmod +x "$destination"
}

copy_symlinks_functions() {
  cp "$REPO_ROOT/dot_config/prb/functions/symlinks.sh" "$BATS_TEST_TMPDIR/symlinks.sh"
}

@test "agents-layout shell-quotes a directory containing quotes and metacharacters" {
  local target="$BATS_TEST_TMPDIR/repo ' ; touch injected ; #"
  local pwd_log="$BATS_TEST_TMPDIR/it2-pwd"
  mkdir -p "$target"
  write_executable "$BATS_TEST_TMPDIR/bin/it2" \
    '#!/usr/bin/env bash' \
    'if [[ "$1" == session && "$2" == run ]]; then' \
    '  bash -c "$3; printf '\''%s\\n'\'' \"\$PWD\" >\"\$IT2_PWD_LOG\""' \
    'fi'

  cd "$BATS_TEST_TMPDIR"
  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" IT2_PWD_LOG="$pwd_log" TERM=xterm \
    bash "$REPO_ROOT/dot_config/prb/bin/executable_agents-layout.sh" -n 1 "$target"

  [[ "$status" -eq 0 ]]
  [[ "$(<"$pwd_log")" == "$target" ]]
  [[ ! -e "$BATS_TEST_TMPDIR/injected" ]]
}

@test "deref moves a relative file target and creates the reverse symlink" {
  copy_symlinks_functions
  mkdir -p "$BATS_TEST_TMPDIR/links" "$BATS_TEST_TMPDIR/data"
  printf 'payload\n' >"$BATS_TEST_TMPDIR/data/target.txt"
  ln -s ../data/target.txt "$BATS_TEST_TMPDIR/links/item"

  run bash -c 'source "$1"; deref "$2"' _ "$BATS_TEST_TMPDIR/symlinks.sh" "$BATS_TEST_TMPDIR/links/item"

  [[ "$status" -eq 0 ]]
  [[ ! -L "$BATS_TEST_TMPDIR/links/item" ]]
  [[ "$(<"$BATS_TEST_TMPDIR/links/item")" == payload ]]
  [[ -L "$BATS_TEST_TMPDIR/data/target.txt" ]]
  [[ "$(readlink "$BATS_TEST_TMPDIR/data/target.txt")" == "$(grealpath "$BATS_TEST_TMPDIR/links/item")" ]]
}

@test "deref supports directory targets" {
  copy_symlinks_functions
  mkdir -p "$BATS_TEST_TMPDIR/links" "$BATS_TEST_TMPDIR/data/target"
  printf 'payload\n' >"$BATS_TEST_TMPDIR/data/target/file"
  ln -s ../data/target "$BATS_TEST_TMPDIR/links/item"

  run bash -c 'source "$1"; deref "$2"' _ "$BATS_TEST_TMPDIR/symlinks.sh" "$BATS_TEST_TMPDIR/links/item"

  [[ "$status" -eq 0 ]]
  [[ -d "$BATS_TEST_TMPDIR/links/item" && ! -L "$BATS_TEST_TMPDIR/links/item" ]]
  [[ "$(<"$BATS_TEST_TMPDIR/links/item/file")" == payload ]]
  [[ -L "$BATS_TEST_TMPDIR/data/target" ]]
}

@test "deref restores the original state when reverse-link creation fails" {
  copy_symlinks_functions
  mkdir -p "$BATS_TEST_TMPDIR/links" "$BATS_TEST_TMPDIR/data"
  printf 'payload\n' >"$BATS_TEST_TMPDIR/data/target.txt"
  ln -s ../data/target.txt "$BATS_TEST_TMPDIR/links/item"
  write_executable "$BATS_TEST_TMPDIR/bin/ln" '#!/usr/bin/env bash' 'exit 1'

  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" bash -c 'source "$1"; deref "$2"' _ \
    "$BATS_TEST_TMPDIR/symlinks.sh" "$BATS_TEST_TMPDIR/links/item"

  [[ "$status" -ne 0 ]]
  [[ -L "$BATS_TEST_TMPDIR/links/item" ]]
  [[ "$(readlink "$BATS_TEST_TMPDIR/links/item")" == ../data/target.txt ]]
  [[ ! -L "$BATS_TEST_TMPDIR/data/target.txt" ]]
  [[ "$(<"$BATS_TEST_TMPDIR/data/target.txt")" == payload ]]
  [[ -z "$(find "$BATS_TEST_TMPDIR/links" -maxdepth 1 -name '.deref.*' -print -quit)" ]]
}

@test "_git_confirm accepts input in Bash and Zsh" {
  run bash -c 'source "$1"; printf "y\n" | _git_confirm "Continue?"' _ \
    "$REPO_ROOT/dot_config/prb/functions/git.sh"
  [[ "$status" -eq 0 ]]

  run zsh -c 'source "$1"; printf "y\n" | _git_confirm "Continue?"' _ \
    "$REPO_ROOT/dot_config/prb/functions/git.sh"
  [[ "$status" -eq 0 ]]
}

@test "gsf cancellation is a successful no-op and gstf rejects an ordinal shift" {
  run bash -c '
    source "$1"
    git() {
      case "$1 $2" in
        "for-each-ref refs/heads/") printf "main\n" ;;
        "stash list") printf "stash@{0}\told-oid\tsubject\n" ;;
        "rev-parse --verify") printf "new-oid\n" ;;
        "stash pop") touch "$2" ;;
      esac
    }
    fzf() { return 130; }
    gsf || exit 1
    fzf() { cat; }
    gstf && exit 1
    [[ ! -e stash@{0} ]]
  ' _ "$REPO_ROOT/dot_config/prb/functions/git.sh"

  [[ "$status" -eq 0 ]]
}

@test "Git fetches Codex plugins over HTTPS and keeps GitHub pushes and other fetches on SSH" {
  export GIT_CONFIG_GLOBAL="$REPO_ROOT/dot_config/git/gitconfig.tmpl" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=0
  cd "$BATS_TEST_TMPDIR"
  git init -q
  git remote add plugins https://github.com/openai/plugins.git
  git remote add codex https://github.com/openai/codex.git

  [[ "$(git remote get-url plugins)" == https://github.com/openai/plugins.git ]]
  [[ "$(git remote get-url --push plugins)" == git@github.com:openai/plugins.git ]]
  [[ "$(git remote get-url codex)" == git@github.com:openai/codex.git ]]
  [[ "$(git remote get-url --push codex)" == git@github.com:openai/codex.git ]]
}

@test "git dm preserves main, the current branch, and unmerged branches while rb cancellation is a no-op" {
  local repo="$BATS_TEST_TMPDIR/repo"
  local aliases="$BATS_TEST_TMPDIR/aliases.config"
  local dm rb
  sed -n '1,/^\[apply\]/p' "$REPO_ROOT/dot_config/git/gitconfig.tmpl" >"$aliases"
  dm="$(git config --file "$aliases" --get alias.dm)"
  rb="$(git config --file "$aliases" --get alias.rb)"

  git init -q -b main "$repo"
  git -C "$repo" config user.name Test
  git -C "$repo" config user.email test@example.com
  printf 'base\n' >"$repo/file"
  git -C "$repo" add file
  git -C "$repo" commit -qm base
  git -C "$repo" branch merged
  git -C "$repo" switch -qc unmerged
  printf 'unmerged\n' >>"$repo/file"
  git -C "$repo" commit -qam unmerged
  git -C "$repo" switch -qc current main
  git -C "$repo" config alias.dm "$dm"
  git -C "$repo" config alias.rb "$rb"

  run git -C "$repo" dm
  [[ "$status" -eq 0 ]]
  run git -C "$repo" show-ref --verify --quiet refs/heads/merged
  [[ "$status" -ne 0 ]]
  git -C "$repo" show-ref --verify --quiet refs/heads/main
  git -C "$repo" show-ref --verify --quiet refs/heads/current
  git -C "$repo" show-ref --verify --quiet refs/heads/unmerged

  write_executable "$BATS_TEST_TMPDIR/bin/fzf" '#!/usr/bin/env bash' 'exit 130'
  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" git -C "$repo" rb
  [[ "$status" -eq 0 ]]
  [[ "$(git -C "$repo" branch --show-current)" == current ]]
}

@test "aliases lists entries from every aliases/*.sh module" {
  mkdir -p "$BATS_TEST_TMPDIR/config"
  ln -s "$REPO_ROOT/dot_config/prb" "$BATS_TEST_TMPDIR/config/prb"

  run env XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config" bash -c \
    'source "$1"; fzf() { cat; }; aliases' _ "$REPO_ROOT/dot_config/prb/functions/shell.sh"

  [[ "$status" -eq 0 ]]
  [[ "$output" == *$'\nbasics:g:'* ]]
  [[ "$output" == *$'\nlocations:dot:'* ]]
  [[ "$output" == *$'\nmacos:dl:'* ]]
}

@test "shell previews show fixture content with and without bat" {
  local bin="$BATS_TEST_TMPDIR/bin" config="$BATS_TEST_TMPDIR/config"
  local shown="quoted 'value'; literal \$HOME"
  mkdir -p "$config/prb/aliases" "$config/prb/functions"
  printf 'alias sample_alias="echo alias body"\n' >"$config/prb/aliases/sample.sh"
  printf 'function sample_func() {\n  echo function body\n}\n' >"$config/prb/sample.sh"
  touch "$config/prb/functions/empty.sh"
  local tool
  for tool in awk basename cat env grep sort; do
    ln -s "$(command -v "$tool")" "$bin/$tool"
  done
  cat >"$bin/fzf" <<'EOF'
#!/bin/bash
set -eu
for arg; do
  case "$arg" in
  --delimiter=*) delimiter="${arg#*=}" ;;
  --preview=*) preview="${arg#*=}" ;;
  esac
done
IFS= read -r row
if [[ "$delimiter" == : ]]; then
  IFS=: read -r module name description <<<"$row"
  printf -v quoted '%q' "$name"
  preview="${preview//\{2\}/$quoted}"
else
  printf -v quoted '%q' "$row"
  preview="${preview//\{\}/$quoted}"
fi
exec /bin/zsh -fc "$preview"
EOF
  chmod +x "$bin/fzf"

  local viewer example prefix command filter expected language
  for viewer in cat bat; do
    if [[ "$viewer" == bat ]]; then
      write_executable "$bin/bat" '#!/bin/bash' 'printf "bat %s\n" "$*"' 'exec cat'
    fi
    for example in alias function visible token; do
      case "$example" in
      alias) command=aliases filter=sample_alias expected='alias sample_alias="echo alias body"' language=bash ;;
      function) command=funcs filter=sample_func expected=$'function sample_func() {\n  echo function body\n}' language=bash ;;
      visible) command=envs filter=DUMMY_VISIBLE expected="DUMMY_VISIBLE=$shown" language=sh ;;
      token) command=envs filter=DUMMY_TOKEN expected='DUMMY_TOKEN=<redacted>' language=sh ;;
      esac
      prefix=""
      if [[ "$viewer" == bat ]]; then
        prefix="bat --style=plain --language=$language --color=always"$'\n'
      fi
      run /usr/bin/env -i HOME="$BATS_TEST_TMPDIR" XDG_CONFIG_HOME="$config" PATH="$bin" \
        DUMMY_VISIBLE="$shown" DUMMY_TOKEN=dummy-private-value \
        /bin/bash -s -- "$REPO_ROOT/dot_config/prb/functions/shell.sh" "$command" "$filter" <<'EOF'
source "$1"
"$2" "$3"
EOF
      [[ "$status" -eq 0 ]]
      [[ "$output" == "$prefix$expected" ]]
    done
  done
}

@test "completion hook tracks the active Homebrew keg and preserves generator fallback" {
  local home="$BATS_TEST_TMPDIR/home" fresh="$BATS_TEST_TMPDIR/fresh" bin="$BATS_TEST_TMPDIR/bin"
  local brew="$BATS_TEST_TMPDIR/brew" keg="$BATS_TEST_TMPDIR/brew/Cellar/gh"
  local completions=share/zsh/site-functions
  local site="$brew/$completions" zfunc="$home/.zfunc"
  local hook="$REPO_ROOT/dot_setup/run_onchange_generate_zsh_completions.sh"
  local custom="$home/custom/$completions"
  mkdir -p "$fresh" "$zfunc" "$custom" "$brew/bin" "$site" "$keg"/{1,2}/{bin,"$completions"}
  local tool version
  for tool in ln mkdir mktemp readlink rm; do
    ln -s "$(command -v "$tool")" "$bin/$tool"
  done
  for version in 1 2; do
    write_executable "$keg/$version/bin/gh" '#!/bin/bash' 'printf "brew generator %s\n" "$*"'
    printf '#compdef gh\nprint -r -- package-version-%s\n' "$version" >"$keg/$version/$completions/_gh"
  done
  write_executable "$brew/bin/brew" '#!/bin/bash' 'exit 1'
  ln -s "$keg/1/bin/gh" "$brew/bin/gh"
  ln -s "$keg/1/$completions/_gh" "$site/_gh"
  printf 'old snapshot\n' >"$zfunc/_gh"
  printf 'retired snapshot\n' >"$zfunc/_openclaw"
  printf 'missing command snapshot\n' >"$zfunc/_starship"
  printf 'user completion\n' >"$custom/_just"
  ln -s "$custom/_just" "$zfunc/_just"
  write_executable "$bin/just" '#!/bin/bash' 'printf "just generator %s\n" "$*"'

  run /usr/bin/env -i HOME="$fresh" HOMEBREW_PREFIX="$brew" PATH="$brew/bin:$bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ "$(readlink "$fresh/.zfunc/_gh")" == "$site/_gh" ]]

  run /usr/bin/env -i HOME="$home" HOMEBREW_PREFIX="$brew" PATH="$brew/bin:$bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ "$(readlink "$zfunc/_gh")" == "$site/_gh" ]]
  [[ ! -e "$zfunc/_openclaw" ]]
  [[ "$(<"$zfunc/_starship")" == 'missing command snapshot' ]]
  [[ "$(readlink "$zfunc/_just")" == "$custom/_just" ]]
  [[ "$(<"$custom/_just")" == 'user completion' ]]

  ln -sf "$keg/2/bin/gh" "$brew/bin/gh"
  ln -sf "$keg/2/$completions/_gh" "$site/_gh"
  run /usr/bin/env -i HOME="$home" HOMEBREW_PREFIX="$brew" /bin/zsh -fs <<'EOF'
fpath=("$HOME/.zfunc" "${fpath[@]}")
autoload -Uz compinit
compinit -i -D
[[ ${_comps[gh]} == _gh ]] && _gh
EOF
  [[ "$status" -eq 0 ]]
  [[ "$output" == package-version-2 ]]

  write_executable "$bin/gh" '#!/bin/bash' 'printf "partial output\n"; exit 1'
  run /usr/bin/env -i HOME="$home" HOMEBREW_PREFIX="$brew" PATH="$bin:$brew/bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ "$output" == *'gh (generation failed)'* ]]
  [[ "$(readlink "$zfunc/_gh")" == "$site/_gh" ]]
  [[ -z "$(find "$zfunc" -name '.completion.*' -print -quit)" ]]

  write_executable "$bin/gh" '#!/bin/bash' 'printf "local generator %s\n" "$*"'
  run /usr/bin/env -i HOME="$home" HOMEBREW_PREFIX="$brew" PATH="$bin:$brew/bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ ! -L "$zfunc/_gh" ]]
  [[ "$(<"$zfunc/_gh")" == 'local generator completion -s zsh' ]]

  mkdir -p "$brew/Cellar/other/1/$completions"
  printf '#compdef gh\nother provider\n' >"$brew/Cellar/other/1/$completions/_gh"
  ln -sf "$brew/Cellar/other/1/$completions/_gh" "$site/_gh"
  run /usr/bin/env -i HOME="$home" HOMEBREW_PREFIX="$brew" PATH="$brew/bin:$bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ ! -L "$zfunc/_gh" ]]
  [[ "$(<"$zfunc/_gh")" == 'brew generator completion -s zsh' ]]

  ln -sf "$keg/2/$completions/_gh" "$site/_gh"
  ln -sf "$site/_gh" "$zfunc/_gh"
  run /usr/bin/env -i HOME="$home" PATH="$brew/bin:$bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ ! -L "$zfunc/_gh" ]]
  [[ "$(<"$zfunc/_gh")" == 'brew generator completion -s zsh' ]]

  mv "$brew" "$brew.removed"
  [[ -L "$fresh/.zfunc/_gh" && ! -e "$fresh/.zfunc/_gh" ]]
  run /usr/bin/env -i HOME="$fresh" PATH="$bin" /bin/bash "$hook"
  [[ "$status" -eq 0 ]]
  [[ ! -L "$fresh/.zfunc/_gh" ]]
  [[ "$(<"$fresh/.zfunc/_gh")" == 'local generator completion -s zsh' ]]
}

@test "Vim starts without the optional Amix runtime and loads the custom config" {
  mkdir -p "$BATS_TEST_TMPDIR/home"

  run env HOME="$BATS_TEST_TMPDIR/home" vim -Nu "$REPO_ROOT/dot_vimrc" -n -es '+qa!'
  [[ "$status" -eq 0 ]]

  run vim -Nu NONE -n -es -S "$REPO_ROOT/dot_vim_runtime/my_configs.vim" '+qa!'
  [[ "$status" -eq 0 ]]
}

@test "agent shells override git autostash and autocorrect while other shells keep gitconfig" {
  run env -u CLAUDECODE -u CODEX_THREAD_ID -u GIT_CONFIG_COUNT CLAUDECODE=1 zsh -fc \
    'source "$1"; git config --get rebase.autoStash; git config --get help.autocorrect' _ "$REPO_ROOT/dot_zshenv"
  [[ "$status" -eq 0 ]]
  [[ "${lines[0]}" == false ]]
  [[ "${lines[1]}" == never ]]

  run env -u CLAUDECODE -u CODEX_THREAD_ID -u GIT_CONFIG_COUNT zsh -fc \
    'source "$1"; [[ -z "${GIT_CONFIG_COUNT:-}" ]]' _ "$REPO_ROOT/dot_zshenv"
  [[ "$status" -eq 0 ]]

  run env -u CLAUDECODE -u CODEX_THREAD_ID CLAUDECODE=1 GIT_CONFIG_COUNT=0 zsh -fc \
    'source "$1"; printf "%s\n" "$GIT_CONFIG_COUNT"' _ "$REPO_ROOT/dot_zshenv"
  [[ "$status" -eq 0 ]]
  [[ "$output" == 0 ]]
}

# Stub both commands so a regression cannot launch a real Cargo update.
stub_cargo_updater() {
  write_executable "$BATS_TEST_TMPDIR/bin/cargo" \
    '#!/bin/bash' \
    'printf "args: %s\n" "$*"' \
    'printf "%s\n" "$CARGO_TEST_OUTPUT"' \
    'printf "diagnostic\n" >&2' \
    'exit "$CARGO_TEST_RESULT"'
  write_executable "$BATS_TEST_TMPDIR/bin/cargo-install-update" '#!/bin/bash' 'exit 1'
}

run_cargo_updater() {
  local shell="$1" fixture="$2" result="$3"
  run --separate-stderr env PATH="$BATS_TEST_TMPDIR/bin:$PATH" CARGO_TEST_OUTPUT="$fixture" CARGO_TEST_RESULT="$result" \
    "$shell" -c '
      source "$1"
      set +o pipefail
      before=$(set -o)
      result=0
      upgrade_cargo_globals --git --list || result=$?
      [[ $(set -o) == "$before" ]] || exit 99
      exit "$result"
    ' _ "$REPO_ROOT/dot_config/prb/functions/dev.sh"
}

@test "Cargo updater fails on Git table errors even when the command succeeds" {
  stub_cargo_updater
  local fixture shell
  fixture=$'Package     Installed                                 Latest                           Needs update\nanchor-cli  bcc23b3d53cddae86db1a5aebe1d4ff758199cfc  git error: unsupported URL protocol  No\n\nNo git packages need updating.'
  for shell in /bin/bash /bin/zsh; do
    run_cargo_updater "$shell" "$fixture" 0
    [[ "$status" -eq 1 ]]
    [[ "$output" == *"$fixture"* ]]
  done
}

@test "Cargo updater propagates failure from the command" {
  stub_cargo_updater
  local shell
  for shell in /bin/bash /bin/zsh; do
    run_cargo_updater "$shell" 'Update failed.' 7
    [[ "$status" -eq 7 ]]
    [[ "$output" == *'Update failed.'* ]]
    [[ "$stderr" == diagnostic ]]
  done
}

@test "Cargo updater preserves options and accepts successful Git rows and non-table diagnostics" {
  stub_cargo_updater
  local fixture shell
  fixture=$'Package   Installed                                 Latest                                    Needs update\navm       bcc23b3d53cddae86db1a5aebe1d4ff758199cfc  bcc23b3d53cddae86db1a5aebe1d4ff758199cfc  No\n\nbuild script: git error: retrying\navm       bcc23b3d53cddae86db1a5aebe1d4ff758199cfc  git error: example  No'
  for shell in /bin/bash /bin/zsh; do
    run_cargo_updater "$shell" "$fixture" 0
    [[ "$status" -eq 0 ]]
    [[ "$output" == *'args: install-update --all --cooldown 7d --git --list'* ]]
    [[ "$output" == *"$fixture"* ]]
    [[ "$stderr" == diagnostic ]]
  done
}
