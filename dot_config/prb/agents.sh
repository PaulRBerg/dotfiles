#!/usr/bin/env bash
# shellcheck disable=SC2139 # Expand CODEX_MODEL when defining aliases.

###############################################################################
# CONSTANTS                                                                   #
###############################################################################

CODEX_MODEL="gpt-6.2-astra"

# Lite headless Claude: skip hooks, CLAUDE.md, bundled skills, auto-memory, and
# nonessential network traffic (~3.5x faster one-shot skill runs). Keep
# --setting-sources user: user settings are what make /commit et al. resolve.
# --bare would be faster still but refuses OAuth/keychain auth (needs an API key).
CLAUDE_LITE_ENV=(
  'CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1'
  'CLAUDE_CODE_DISABLE_CLAUDE_MDS=1'
  'CLAUDE_CODE_DISABLE_BUNDLED_SKILLS=1'
  'CLAUDE_CODE_DISABLE_AUTO_MEMORY=1'
)
CLAUDE_LITE_FLAGS=(
  --no-session-persistence
  --output-format json
  --permission-mode bypassPermissions
  --allow-dangerously-skip-permissions
  --strict-mcp-config
  --setting-sources user
  --settings '{"disableAllHooks":true}'
)

###############################################################################
# ALIASES                                                                     #
###############################################################################

alias c="codex -m $CODEX_MODEL"
alias cv="codex-voice.exp -m $CODEX_MODEL"
alias c_a="codex -m gpt-6.2-astra"
alias c_s="codex -m gpt-6.2-sol"
alias c_t="codex -m gpt-6.1-terra"
alias c_l="codex -m gpt-6-luna"
alias cda="cd ~/.agents"
alias cd_agents="cd ~/.agents"
alias cd_claude="cd ~/.claude"
alias cd_codex="cd ~/.codex"
alias cd_omp="cd ~/.omp"
alias cd_sk="cd ~/projects/agent-skills"
alias cd_skp="cd ~/projects/agent-skills-private"
alias cl="claude --dangerously-skip-permissions"
alias edit_claude="code ~/.claude"
alias edit_codex="code ~/.codex"

###############################################################################
# FUNCTIONS                                                                   #
###############################################################################

# Claude Code commit
function ccc() {
  _require_ai_commit || return 1

  if ! git rev-parse --git-dir &>/dev/null; then
    echo "❌ Error: Not in a git repository"
    return 1
  fi

  if [[ -z "$(git status --porcelain)" ]]; then
    echo "No changes to commit (working tree clean)"
    return 0
  fi

  [[ $# -eq 0 ]] && set -- --all

  _run_claude_skill "Claude is git committing..." "/commit $*" \
    --effort medium \
    --model sonnet \
    --tools Bash,Read
}

# Claude Code commit and push
# Best suited for feature branches with upstream configured
function cccp() {
  ccc --all --push
}

# Claude Code commit staged
# Commits only the currently staged index (git add your specific changes first)
function ccs() {
  ccc --staged "$@"
}

# Claude Code commit staged and push
function ccsp() {
  ccc --staged --push "$@"
}

# Claude Code bump release
function ccbump() {
  _run_claude_skill "Claude is bumping release..." "/release-bumper $*"
}

# Sandboxed Claude for trying external plugins without touching ~/.claude:
# CLAUDE_CONFIG_DIR keeps settings, hooks, skills, and session state under
# ~/.claude-lab, and every clone with a .claude-plugin/plugin.json manifest in
# ~/.claude-lab/plugins loads for the session only. Add one with
# `gh repo clone owner/repo ~/.claude-lab/plugins/repo`. Each run overwrites the
# lab settings.json with a copy of ~/.claude/settings.json minus hooks and
# enabledPlugins, so the sandbox runs only the --plugin-dir plugins.
function claude_lab() {
  local lab="$HOME/.claude-lab"
  mkdir -p "$lab/plugins" || return 1
  jq 'del(.hooks, .enabledPlugins)' "$HOME/.claude/settings.json" >"$lab/settings.json" || return 1
  CLAUDE_CONFIG_DIR="$lab" claude --dangerously-skip-permissions --plugin-dir "$lab/plugins" "$@"
}

# TODO archive
function ccta() {
  local input_path="$PWD"
  if [[ $# -gt 0 && "$1" != -* ]]; then
    input_path="$1"
    shift
  fi

  local start_dir
  if [[ -d "$input_path" ]]; then
    start_dir=$(cd "$input_path" && pwd -P) || return 1
  elif [[ -f "$input_path" ]]; then
    start_dir=$(cd "$(dirname "$input_path")" && pwd -P) || return 1
  else
    echo "❌ path not found: $input_path" >&2
    return 1
  fi

  local repo_root
  repo_root=$(git -C "$start_dir" rev-parse --show-toplevel 2>/dev/null) || repo_root="$start_dir"

  local archive_script="${HOME}/.agents/skills/todo-archive/scripts/archive_todo.py"
  if [[ ! -f "$archive_script" ]]; then
    echo "❌ todo-archive helper not found: $archive_script" >&2
    return 1
  fi

  uv run python "$archive_script" --root "$repo_root" "$@"
}

###############################################################################
# PRIVATE                                                                     #
###############################################################################

# Helper to ensure ai-commit is installed (used by Claude's /commit skill).
function _require_ai_commit() {
  if ! command -v ai-commit &>/dev/null; then
    echo "❌ Error: ai-commit is required for this command" >&2
    echo 'Install: cd ~/projects/agent-skills && just toolkit::install-cli' >&2
    return 1
  fi
}

# _run_claude_skill <status-message> <prompt> [extra claude flags...]
# Runs a headless Claude skill in lite mode (see CLAUDE_LITE_ENV/CLAUDE_LITE_FLAGS).
function _run_claude_skill() {
  local status_message="$1" prompt="$2"
  shift 2

  # Hard timeout so a stall can never become an unbounded hang (coreutils
  # ships `gtimeout` on macOS, `timeout` on Linux). Override with CCC_TIMEOUT.
  local timeout_cmd=""
  if command -v timeout &>/dev/null; then
    timeout_cmd="timeout"
  elif command -v gtimeout &>/dev/null; then
    timeout_cmd="gtimeout"
  fi

  # Capture output in files so background workers cannot hold a capture pipe
  # open after Claude exits. Close stdin: the complete prompt is in argv.
  # The skills this runs invoke helper scripts; this wrapper is noninteractive,
  # so Claude needs bypass mode instead of a permission prompt it cannot
  # surface. GIT_TERMINAL_PROMPT=0 turns a hidden credential prompt (e.g.
  # cccp/--push) into a fast failure instead of an invisible hang.
  local out err rc
  out=$(mktemp) || return 1
  err=$(mktemp) || {
    rm -f "$out"
    return 1
  }

  local -a claude_command=(env GIT_TERMINAL_PROMPT=0 "${CLAUDE_LITE_ENV[@]}")
  [[ -n "$timeout_cmd" ]] && claude_command+=("$timeout_cmd" "${CCC_TIMEOUT:-300}")
  claude_command+=(claude "${CLAUDE_LITE_FLAGS[@]}" "$@" --print "$prompt")

  # Gum 2's spinner queries modes 2026/2027 with its input reader disabled,
  # leaking terminal replies into the shell. A plain status line needs no TTY.
  printf '%s\n' "$status_message" >&2
  rc=0
  "${claude_command[@]}" </dev/null >"$out" 2>"$err" || rc=$?

  if ((rc != 0)) || ! jq -er 'select(.is_error != true) | .result | select(type == "string" and length > 0)' "$out"; then
    echo "❌ claude skill failed (exit ${rc}; 124 = timed out)" >&2
    jq -r '.result // empty, .errors[]?' "$out" >&2 2>/dev/null || true
    [[ -s "$err" ]] && sed 's/^/   /' "$err" >&2
    rm -f "$out" "$err"
    return 1
  fi

  rm -f "$out" "$err"
}
