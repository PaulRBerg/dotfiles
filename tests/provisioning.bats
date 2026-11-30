#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup() {
  export TEST_ROOT="$BATS_TEST_TMPDIR/case"
  export MOCK_BIN="$TEST_ROOT/bin"
  export MOCK_LOG="$TEST_ROOT/commands.log"
  export REPO_ROOT="$BATS_TEST_DIRNAME/.."
  mkdir -p "$MOCK_BIN"
}

setup_hook_home() {
  export HOME="$TEST_ROOT/home"
  export PATH="$MOCK_BIN:$PATH"
  mkdir -p "$HOME/.setup/lib"
  cp "$REPO_ROOT/dot_setup/lib/common.sh" "$HOME/.setup/lib/common.sh"
}

render_python_hook() {
  local hook="$1" python_version="$2"
  local source_dir="$TEST_ROOT/source"
  mkdir -p "$source_dir/dot_config/uv"
  printf '  %s\n' "$python_version" >"$source_dir/dot_config/uv/dot_python-version"
  chezmoi --config /dev/null --config-format=toml --cache "$TEST_ROOT/cache" --source "$source_dir" \
    execute-template --file "$REPO_ROOT/dot_setup/$hook.sh.tmpl" >"$TEST_ROOT/$hook.sh"
}

@test "ensure_symlink accepts correct links and reports mutation failures" {
  run bash -ec '
    source "$1/dot_setup/lib/common.sh"
    tmpdir="$2/links"
    mkdir -p "$tmpdir"
    ln -s source-a "$tmpdir/link"
    output=$(ensure_symlink "$tmpdir/link" source-a)
    [[ -z "$output" ]]
    ensure_symlink "$tmpdir/link" source-b
    [[ "$(readlink "$tmpdir/link")" == source-b ]]
    mkdir "$tmpdir/directory"
    ! ensure_symlink "$tmpdir/directory" source-c
  ' _ "$REPO_ROOT" "$TEST_ROOT"

  [[ "$status" -eq 0 ]]
}

@test "uv tool provisioning follows the shared Python pin and keeps Serena on 3.13" {
  setup_hook_home
  render_python_hook run_onchange_setup_uv_tools 3.16
  cat >"$MOCK_BIN/uv" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$MOCK_LOG"
EOF
  chmod +x "$MOCK_BIN/uv"

  run bash "$TEST_ROOT/run_onchange_setup_uv_tools.sh"

  [[ "$status" -eq 0 ]]
  grep -Fxq 'python install --quiet 3.16' "$MOCK_LOG"
  grep -Fxq 'python install --quiet 3.13' "$MOCK_LOG"
  grep -Fxq 'tool install --quiet ruff --python 3.16' "$MOCK_LOG"
  grep -Fxq 'tool install --quiet git+https://github.com/oraios/serena@main --python 3.13' "$MOCK_LOG"
}

@test "Data Wrangler retries a failed dependency install without rebuilding its venv" {
  setup_hook_home
  render_python_hook run_onchange_setup_data_wrangler 3.16
  venv="$HOME/.venvs/data-wrangler"
  kernels="$HOME/Library/Jupyter/kernels"
  mkdir -p "$kernels/data-wrangler-py314" "$kernels/data-wrangler-py315"
  touch "$TEST_ROOT/fail-pip"
  cat >"$MOCK_BIN/uv" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$MOCK_LOG"
case "$1" in
venv)
  mkdir -p "$4/bin"
  cat >"$4/bin/python" <<PYTHON
#!/usr/bin/env bash
printf '%s\n' '$3'
PYTHON
  chmod +x "$4/bin/python"
  ;;
pip)
  [[ ! -e "$TEST_ROOT/fail-pip" ]] || exit 23
  ;;
*) exit 1 ;;
esac
EOF
  chmod +x "$MOCK_BIN/uv"

  run bash "$TEST_ROOT/run_onchange_setup_data_wrangler.sh"

  [[ "$status" -eq 23 ]]
  [[ -x "$venv/bin/python" ]]
  [[ -d "$kernels/data-wrangler-py314" ]]
  [[ ! -e "$kernels/data-wrangler-py316" ]]
  rm "$TEST_ROOT/fail-pip"

  run bash "$TEST_ROOT/run_onchange_setup_data_wrangler.sh"

  [[ "$status" -eq 0 ]]
  [[ "$(<"$MOCK_LOG")" == "$(printf '%s\n' \
    "venv --python 3.16 $venv" \
    "pip install --python $venv/bin/python ipykernel pandas pyarrow" \
    "pip install --python $venv/bin/python ipykernel pandas pyarrow")" ]]
  [[ ! -e "$kernels/data-wrangler-py314" ]]
  [[ -d "$kernels/data-wrangler-py315" ]]
  jq -e --arg python "$venv/bin/python" \
    '.argv[0] == $python and .display_name == "Data Wrangler (Python 3.16)"' \
    "$kernels/data-wrangler-py316/kernel.json"
}

@test "editor hooks link their shared settings, stay quiet on rerun, and stop at conflicting directories" {
  setup_hook_home
  vscode="$HOME/Library/Application Support/Code/User"
  cursor="$HOME/Library/Application Support/Cursor/User"
  hooks=("$REPO_ROOT/dot_setup/run_onchange_setup_biome.sh" "$REPO_ROOT/dot_setup/run_onchange_sync_vscode_cursor.sh")
  for hook in "${hooks[@]}"; do
    run bash "$hook"
    [[ "$status" -eq 0 && -n "$output" ]]
    run bash "$hook"
    [[ "$status" -eq 0 && -z "$output" ]]
  done
  for editor in "$vscode" "$cursor"; do
    [[ "$(readlink "$editor/biome.jsonc")" == "$HOME/.biome/biome.jsonc" ]]
  done
  for file in keybindings.json settings.json tasks.json; do
    [[ "$(readlink "$cursor/$file")" == "$vscode/$file" ]]
  done

  rm "$vscode/biome.jsonc" "$cursor/biome.jsonc" "$cursor/settings.json" "$cursor/tasks.json"
  mkdir "$vscode/biome.jsonc" "$cursor/settings.json"
  for hook in "${hooks[@]}"; do
    run bash "$hook"
    [[ "$status" -ne 0 ]]
  done
  [[ -d "$vscode/biome.jsonc" && ! -L "$cursor/biome.jsonc" ]]
  [[ -d "$cursor/settings.json" && ! -L "$cursor/tasks.json" ]]
}

@test "install_bun_globals attempts later packages and trust after failures" {
  cat >"$MOCK_BIN/bun" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$1" in
add)
  printf 'add %s\n' "${*: -1}" >>"$MOCK_LOG"
  [[ "${*: -1}" != "tsx" ]]
  ;;
pm)
  if [[ "$2" == "untrusted" ]]; then
    printf './node_modules/yarn\n'
  else
    printf 'trust %s\n' "${*: -1}" >>"$MOCK_LOG"
    exit 1
  fi
  ;;
*) exit 1 ;;
esac
EOF
  chmod +x "$MOCK_BIN/bun"

  run bash -c 'BUN_INSTALL="$1"; PATH="$1:$PATH"; source "$2/dot_setup/lib/bun_packages.sh"; install_bun_globals' _ "$MOCK_BIN" "$REPO_ROOT"

  [[ "$status" -ne 0 ]]
  grep -Fxq 'add yarn' "$MOCK_LOG"
  grep -Fxq 'trust yarn' "$MOCK_LOG"
  [[ "$output" != *'All global packages installed!'* ]]
}

@test "cleanup-safe attempts every cleanup after failures and exits nonzero" {
  cat >"$MOCK_BIN/uname" <<'EOF'
#!/usr/bin/env bash
printf 'Darwin\n'
EOF
  cat >"$MOCK_BIN/brew" <<'EOF'
#!/usr/bin/env bash
printf 'brew\n' >>"$MOCK_LOG"
exit 1
EOF
  cat >"$MOCK_BIN/uv" <<'EOF'
#!/usr/bin/env bash
printf 'uv\n' >>"$MOCK_LOG"
EOF
  cat >"$MOCK_BIN/pnpm" <<'EOF'
#!/usr/bin/env bash
printf 'pnpm\n' >>"$MOCK_LOG"
exit 1
EOF
  cat >"$MOCK_BIN/go" <<'EOF'
#!/usr/bin/env bash
printf 'go\n' >>"$MOCK_LOG"
EOF
  chmod +x "$MOCK_BIN/uname" "$MOCK_BIN/brew" "$MOCK_BIN/uv" "$MOCK_BIN/pnpm" "$MOCK_BIN/go"

  run bash -c 'printf "clean safe caches\n" | PATH="$1:$PATH" "$2/.agents/skills/mac-efficiency-cleanup/scripts/cleanup-safe.sh" --execute' _ "$MOCK_BIN" "$REPO_ROOT"

  [[ "$status" -ne 0 ]]
  [[ "$(sort "$MOCK_LOG")" == $'brew\ngo\npnpm\nuv' ]]
  [[ "$output" == *'One or more safe cleanup actions failed.'* ]]
}
