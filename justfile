set shell := ["bash", "-euo", "pipefail", "-c"]

export RUST_LOG := "warn"

# ---------------------------------------------------------------------------- #
#                                  CONSTANTS                                   #
# ---------------------------------------------------------------------------- #

GLOBS_PRETTIER := '"**/*.{md,yaml,yml}"'

# ---------------------------------------------------------------------------- #
#                                    SCRIPTS                                   #
# ---------------------------------------------------------------------------- #

# Show available commands
@default:
    just --list

# Apply changes to the root directory using chezmoi
[script("bash")]
apply:
    OP_ACCOUNT="${OP_ACCOUNT:-my.1password.com}"
    signin_output="$(op signin --account "$OP_ACCOUNT")"
    [[ -z "$signin_output" ]] || eval "$signin_output"
    OP_ACCOUNT="$OP_ACCOUNT" chezmoi apply
alias a := apply

# Sync dotfiles and apply changes
[script("bash")]
sync msg="":
    git add -A
    # Only commit if there are staged changes
    if ! git diff --cached --quiet; then
        if [[ -z "{{ msg }}" ]]; then
            PRB_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/prb"
            source "${PRB_CONFIG_DIR}/agents.sh"
            ccc
        else
            git commit -m "{{ msg }}"
        fi
        git push origin main
    else
        echo "No changes to commit"
    fi
    OP_ACCOUNT="${OP_ACCOUNT:-my.1password.com}"
    signin_output="$(op signin --account "$OP_ACCOUNT")"
    [[ -z "$signin_output" ]] || eval "$signin_output"
    OP_ACCOUNT="$OP_ACCOUNT" gum spin --spinner dot --title "Applying dotfiles..." -- chezmoi apply --force

# ---------------------------------------------------------------------------- #
#                                    CHECKS                                    #
# ---------------------------------------------------------------------------- #

# Run all checks (formatting, static analysis, and regression tests)
[group("checks")]
@full-check:
    just prettier-check
    just plist-check
    just shell-check
    just toml-format-check
    just test
alias fc := full-check

# Format files with project formatters
[group("checks")]
@full-write:
    just prettier-write
    just plist-write
    just shell-write
    just toml-format-write
alias fw := full-write

# Run regression tests
[group("checks")]
@test:
    bats tests/*.bats
    uv run python -m unittest discover -s tests -p 'test_*.py'
alias t := test

# Run local health checks for this chezmoi source tree
[group("checks")]
[script("bash")]
doctor:
    status=0

    echo "== required commands =="
    missing=0
    required=(
        chezmoi
        delta
        difft
        direnv
        fd
        fnm
        fzf
        git
        git-absorb
        gum
        just
        nlx
        nvim
        plutil
        prettier
        shellcheck
        shfmt
        taplo
        zsh
    )
    for cmd in "${required[@]}"; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf 'ok  %s\n' "$cmd"
        else
            printf 'missing  %s\n' "$cmd" >&2
            missing=1
        fi
    done
    if ((missing != 0)); then
        exit 1
    fi

    echo
    echo "== PATH duplicates =="
    duplicates=$(zsh -i -c 'print -rl -- $path' | awk 'NF { seen[$0]++ } END { for (path in seen) if (seen[path] > 1) print path }' | sort)
    if [[ -n "$duplicates" ]]; then
        echo "$duplicates" >&2
        status=1
    else
        echo "ok"
    fi

    echo
    echo "== chezmoi doctor =="
    chezmoi doctor || status=1

    echo
    echo "== chezmoi dry-run apply =="
    chezmoi apply --dry-run --verbose || status=1

    echo
    echo "== rendered shell templates =="
    check_rendered() {
        local file="$1"
        local shell_bin="$2"
        local rendered

        rendered=$(mktemp)
        if chezmoi execute-template <"$file" >"$rendered"; then
            if "$shell_bin" -n "$rendered"; then
                printf 'ok  %s\n' "$file"
            else
                status=1
            fi
        else
            printf 'skip  %s (template render failed)\n' "$file" >&2
        fi
        rm -f "$rendered"
    }

    while IFS= read -r -d '' file; do
        check_rendered "$file" bash
    done < <(fd -0 -e sh.tmpl .)
    check_rendered dot_zshrc zsh
    check_rendered dot_zshenv zsh
    check_rendered dot_zprofile zsh
    check_rendered dot_bashrc bash

    echo
    echo "== prettier =="
    just prettier-check || status=1

    echo
    echo "== plist =="
    just plist-check || status=1

    echo
    echo "== shell-check =="
    just shell-check || status=1

    echo
    echo "== toml-format =="
    just toml-format-check || status=1

    exit "$status"
alias d := doctor

# Check Prettier formatting (all, or only the given files)
[group("checks")]
@prettier-check +globs=GLOBS_PRETTIER:
    nlx prettier --check {{ globs }}
alias pc := prettier-check

# Format using Prettier (all, or only the given files)
[group("checks")]
@prettier-write +globs=GLOBS_PRETTIER:
    nlx prettier --write {{ globs }}
alias pw := prettier-write

# Check plist syntax and canonical XML formatting
[group("checks")]
@plist-check:
    PLIST_MODE=check just _plist
alias plc := plist-check

# Format plist files as canonical XML
[group("checks")]
@plist-write:
    PLIST_MODE=write just _plist
alias plw := plist-write

# Run plist check/write implementation
[group("checks")]
[private]
[script("bash")]
_plist:
    mode="${PLIST_MODE:-}"
    case "$mode" in
    check | write) ;;
    *)
        echo "unknown plist mode: $mode" >&2
        exit 1
        ;;
    esac

    if ! command -v plutil >/dev/null 2>&1; then
        echo "missing plist formatter: install Xcode Command Line Tools (plutil)" >&2
        exit 1
    fi

    status=0
    found=0
    tmpdir=$(mktemp -d)
    trap 'rm -rf "$tmpdir"' EXIT

    while IFS= read -r -d '' file; do
        found=1
        case "$mode" in
        check)
            if ! plutil -lint "$file" >/dev/null; then
                status=1
                continue
            fi

            tmp=$(mktemp "$tmpdir/plist.XXXXXX")
            if ! plutil -convert xml1 -o "$tmp" "$file"; then
                status=1
                continue
            fi
            if ! cmp -s "$file" "$tmp"; then
                printf 'needs format  %s\n' "$file" >&2
                status=1
            fi
            ;;
        write)
            plutil -convert xml1 "$file" || status=1
            ;;
        esac
    done < <(fd -HI -0 -e plist .)

    if ((found == 0)); then
        echo "No plist files found"
    fi
    exit "$status"

# Check shell syntax and formatting (all, or only the given files)
[group("checks")]
[positional-arguments]
@shell-check *files:
    just _shell-tools check "$@"
alias sc := shell-check

# Format shell scripts with shfmt (all, or only the given files)
[group("checks")]
[positional-arguments]
@shell-write *files:
    just _shell-tools write "$@"
alias sw := shell-write

[private]
[positional-arguments]
[script("bash")]
_shell-tools mode *files:
    set -euo pipefail
    mode="$1"
    shift
    if (( $# == 0 )); then
        set -- dot_bashrc dot_zshenv dot_zshrc
        files=$(fd -e sh -e sh.tmpl .)
        while IFS= read -r file; do
            [[ -z "$file" ]] || set -- "$@" "$file"
        done <<< "$files"
    fi

    format_flag=-d
    [[ "$mode" != write ]] || format_flag=-w
    bash_files=()
    format_files=()
    for file in "$@"; do
        case "$file" in
            dot_zshenv|*/dot_zshenv|dot_zshrc|*/dot_zshrc|*.zsh|dot_config/prb/hooks.sh|*/dot_config/prb/hooks.sh)
                if [[ "$mode" == check ]]; then
                    zsh -n -- "$file"
                fi
                shfmt "$format_flag" -ln zsh -i 2 -- "$file"
                ;;
            *.sh.tmpl) format_files+=("$file") ;; # Provisioning fixtures test rendered templates.
            *)
                bash_files+=("$file")
                format_files+=("$file")
                ;;
        esac
    done
    if [[ "$mode" == check && ${bash_files[0]+present} ]]; then
        shellcheck -x -- "${bash_files[@]}"
    fi
    if [[ ${format_files[0]+present} ]]; then
        shfmt "$format_flag" -- "${format_files[@]}"
    fi

# Check TOML formatting (all, or only the given files)
[group("checks")]
@toml-format-check *files:
    taplo format --check {{ files }}
alias tfc := toml-format-check

# Format TOML files in place (all, or only the given files)
[group("checks")]
@toml-format-write *files:
    taplo format {{ files }}
alias tfw := toml-format-write
