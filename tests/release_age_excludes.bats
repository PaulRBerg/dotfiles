#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup_file() {
  local repo_root="$BATS_TEST_DIRNAME/.."
  export fixture_dest="$BATS_FILE_TMPDIR/home"
  export bun_config="$fixture_dest/.config/.bunfig.toml"
  export npm_config="$fixture_dest/.config/npm/npmrc"
  export pnpm_config="$fixture_dest/.config/pnpm/config.yaml"
  export uv_config="$fixture_dest/.config/uv/uv.toml"
  export days=2
  mkdir -p "$fixture_dest"
  chezmoi --config /dev/null --config-format toml --source "$repo_root" --destination "$fixture_dest" \
    --cache "$BATS_FILE_TMPDIR/cache" --persistent-state "$BATS_FILE_TMPDIR/state.boltdb" \
    --override-data "{\"releaseAge\":{\"days\":$days}}" \
    apply --parent-dirs "$fixture_dest/.bunfig.toml" "$bun_config" "$npm_config" "$pnpm_config" "$uv_config"
}

@test "rendered Bun, npm, and pnpm exclusions match the shared list in order" {
  expected="$BATS_TEST_TMPDIR/expected"
  bun_list="$BATS_TEST_TMPDIR/bun"
  npm_list="$BATS_TEST_TMPDIR/npm"
  pnpm_list="$BATS_TEST_TMPDIR/pnpm"

  yq '.releaseAge.jsExcludes[]' "$BATS_TEST_DIRNAME/../.chezmoidata.yaml" >"$expected"
  [[ -s "$expected" ]]
  yq -p toml -o yaml '.install.minimumReleaseAgeExcludes[]' "$bun_config" >"$bun_list"
  sed -n 's/^min-release-age-exclude\[\]=//p' "$npm_config" >"$npm_list"
  yq '.minimumReleaseAgeExclude[]' "$pnpm_config" >"$pnpm_list"

  diff -u --label shared --label bunfig.toml "$expected" "$bun_list"
  diff -u --label shared --label npm/npmrc "$expected" "$npm_list"
  diff -u --label shared --label pnpm/config.yaml "$expected" "$pnpm_list"
}

@test "rendered release cooldown uses seconds for Bun, minutes for pnpm, and days for npm and uv" {
  [[ "$(yq -p toml -o yaml '.install.minimumReleaseAge' "$bun_config")" == "$((days * 86400))" ]]
  [[ "$(yq '.minimumReleaseAge' "$pnpm_config")" == "$((days * 1440))" ]]
  [[ "$(sed -n 's/^min-release-age=//p' "$npm_config")" == "$days" ]]
  [[ "$(yq -p toml -o yaml '.["exclude-newer"]' "$uv_config")" == "$days days" ]]
  [[ "$(yq -p toml -o yaml '.["exclude-newer-package"].ruff' "$uv_config")" == "0 days" ]]
}

@test "package manager configs preserve the Bun fallback symlink and private npmrc" {
  [[ "$(readlink "$fixture_dest/.bunfig.toml")" == .config/.bunfig.toml ]]
  [[ "$(stat -f '%Lp' "$npm_config")" == 600 ]]
}
