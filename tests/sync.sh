#!/bin/bash
# Isolated command-order and failure tests; no real Git, secrets, or deployment.
# Usage: bash tests/sync.sh [private-repo ...]
set -euo pipefail

public_repo=$(dirname "$(dirname "$(realpath "$0")")")
temporary=$(mktemp -d "${TMPDIR:-/tmp/opencode}/dotfiles-sync-test.XXXXXX")
trap 'rm -rf -- "$temporary"' EXIT
export HOME="$temporary/home" TRACE="$temporary/trace" STATE="$temporary/state"
export XDG_CACHE_HOME="$temporary/cache" XDG_CONFIG_HOME="$HOME/.config"
unset DOTFILES_SYNC_TRIGGER
mkdir -p "$HOME/.config/chezmoi/profiles" "$temporary/bin" "$STATE"
export PATH="$temporary/bin:$PATH"

cat > "$temporary/bin/git" <<'EOF'
#!/bin/bash
set -euo pipefail
shift 2 # -C repo
if [ "${1:-}" = -c ]; then shift 2; fi
printf 'git %s\n' "$*" >> "$TRACE"
case "$1" in
add)
  # Real git consumes piped pathspecs; avoid a timing-dependent SIGPIPE in tests.
  if [[ " $* " == *' --pathspec-from-file=- '* ]]; then cat > /dev/null; fi
  ;;
diff)
  if [ "${STAGED:-0}" = 1 ]; then exit 1; fi
  if [ -f "$STATE/captured" ] && [ "${CHANGED:-1}" = 1 ]; then exit 1; fi
  ;;
rev-parse) exit "${NO_UPSTREAM:-0}" ;;
rev-list) echo "${AHEAD:-0}" ;;
pull) exit "${PULL_FAIL:-0}" ;;
push) exit "${PUSH_FAIL:-0}" ;;
esac
EOF

cat > "$temporary/bin/chezmoi" <<'EOF'
#!/bin/bash
set -euo pipefail
while [ "${1:-}" = --config ] || [ "${1:-}" = --source ]; do shift 2; done
printf 'chezmoi %s\n' "$1" >> "$TRACE"
case "$1" in
re-add)
  touch "$STATE/captured"
  exit "${CAPTURE_FAIL:-0}"
  ;;
managed) printf 'managed-file\0' ;;
apply) exit "${APPLY_FAIL:-0}" ;;
source-path) echo /managed-file ;;
esac
EOF

cat > "$temporary/bin/opencode" <<'EOF'
#!/bin/bash
printf 'opencode %s\n' "$*" >> "$TRACE"
EOF
cat > "$temporary/bin/systemctl" <<'EOF'
#!/bin/bash
printf 'systemctl %s\n' "$*" >> "$TRACE"
EOF
chmod +x "$temporary/bin/"*

reset_case() {
  : > "$TRACE"
  rm -f "$STATE/captured"
  rm -f "$XDG_CACHE_HOME"/dotfiles-sync/*.log
  unset STAGED CHANGED NO_UPSTREAM AHEAD PULL_FAIL PUSH_FAIL CAPTURE_FAIL APPLY_FAIL
}

assert_absent() {
  if grep -q -- "$1" "$TRACE"; then
    echo "Unexpected command: $1" >&2
    cat "$TRACE" >&2
    exit 1
  fi
}

expect_failure() {
  if bash "$@" > "$temporary/output" 2>&1; then
    echo "Expected failure: $*" >&2
    exit 1
  fi
}

for source_repo in "$public_repo" "$@"; do
  repo="$temporary/repo"
  mkdir -p "$repo/scripts"
  cp "$source_repo/publish.sh" "$source_repo/apply.sh" "$repo/"
  if [ -f "$source_repo/scripts/profile.sh" ]; then
    cp "$source_repo/scripts/profile.sh" "$repo/scripts/"
    printf 'test-profile\n' > "$repo/profile-id"
    touch "$HOME/.config/chezmoi/profiles/test-profile.toml"
  else
    rm -f "$repo/scripts/profile.sh" "$repo/profile-id"
  fi

  reset_case
  bash "$repo/publish.sh" > "$temporary/output" 2>&1
  # Verify capture precedes commit, which precedes pull and push.
  grep -E '^(chezmoi re-add|git commit|git pull|git push)' "$TRACE" > "$temporary/order"
  cat > "$temporary/expected" <<'EOF'
chezmoi re-add
git commit -m chore(dotfiles): sync managed files
git pull --rebase --no-autostash
git push
EOF
  diff -u "$temporary/expected" "$temporary/order"

  reset_case
  export CHANGED=0
  bash "$repo/publish.sh" > "$temporary/output" 2>&1
  assert_absent 'git commit'
  grep -q '^git pull --rebase --no-autostash$' "$TRACE"
  grep -q '^git push$' "$TRACE"

  for failure in STAGED NO_UPSTREAM AHEAD CAPTURE_FAIL; do
    reset_case
    export "$failure=1"
    expect_failure "$repo/publish.sh"
    assert_absent 'git pull'
    assert_absent 'git push'
  done

  reset_case
  export PULL_FAIL=1
  expect_failure "$repo/publish.sh"
  grep -q '^git commit' "$TRACE"
  assert_absent 'git push'

  reset_case
  export PUSH_FAIL=1
  expect_failure "$repo/publish.sh"

  reset_case
  bash "$repo/apply.sh" > "$temporary/output" 2>&1
  grep -q '^chezmoi apply' "$TRACE"
  assert_absent '^git '

  reset_case
  export APPLY_FAIL=1
  expect_failure "$repo/apply.sh"
  assert_absent '^git '
  assert_absent '^opencode '
  echo "PASS: $source_repo publish/apply"
done

# Test discovery, both action names, and stopping after a profile failure.
reset_case
mkdir -p "$HOME/.config/dotfiles/profiles.d" "$temporary/public" "$temporary/private"
printf 'sourceDir = "%s/public"\n' "$temporary" > "$HOME/.config/chezmoi/chezmoi.toml"
printf 'test-profile\n' > "$temporary/private/profile-id"
ln -s "$temporary/private" "$HOME/.config/dotfiles/profiles.d/test-profile"
for repo in "$temporary/public" "$temporary/private"; do
  for action in publish apply; do
    cat > "$repo/$action.sh" <<'EOF'
#!/bin/bash
printf '%s/%s\n' "$(basename "$(dirname "$0")")" "$(basename "$0")" >> "$TRACE"
printf 'Repository output remains on the terminal.\n'
exit "${ACTION_FAIL:-0}"
EOF
  done
done
for action in publish apply; do
  reset_case
  bash "$public_repo/private_dot_local/bin/executable_dotfiles-sync" "$action"
  printf 'public/%s.sh\nprivate/%s.sh\n' "$action" "$action" > "$temporary/expected"
  diff -u "$temporary/expected" "$TRACE"
  logs=("$XDG_CACHE_HOME"/dotfiles-sync/*.log)
  test "${#logs[@]}" -eq 1
  log=${logs[0]}
  test "$(stat -c %a "$log")" = 600
  test "$(stat -c %a "$(dirname "$log")")" = 700
  grep -q ' RUN_START .*trigger=manual' "$log"
  grep -q "user=$(id -un)" "$log"
  grep -q "uid=$(id -u)" "$log"
  grep -q 'host=' "$log"
  test "$(grep -c ' COMMAND_START ' "$log")" -eq 2
  test "$(grep -c ' COMMAND_END .*status=success exit_code=0' "$log")" -eq 2
  grep -q '^....-..-..T..:..:..Z RUN_END status=success exit_code=0 duration_seconds=' "$log"
  grep -q "public/$action.sh" "$log"
  grep -q "private/$action.sh" "$log"
  if grep -q 'Repository output remains' "$log"; then exit 1; fi
done
reset_case
export ACTION_FAIL=23
expect_failure "$public_repo/private_dot_local/bin/executable_dotfiles-sync" publish
assert_absent 'private/'
log=("$XDG_CACHE_HOME"/dotfiles-sync/*.log)
grep -q ' COMMAND_END .*status=failure exit_code=23' "${log[0]}"
grep -q ' RUN_END status=failure exit_code=23' "${log[0]}"
test "$(grep -c ' COMMAND_START ' "${log[0]}")" -eq 1
if bash "$public_repo/private_dot_local/bin/executable_dotfiles-sync" publish > /dev/null 2>&1; then
  echo 'Expected nonzero status to be preserved.' >&2
  exit 1
else
  test "$?" -eq 23
fi
unset ACTION_FAIL
reset_case
expect_failure "$public_repo/private_dot_local/bin/executable_dotfiles-sync" save
test ! -s "$TRACE"
test -z "$(find "$XDG_CACHE_HOME/dotfiles-sync" -name '*.log' -print -quit)"

# Discovery failures are recorded even before a repository command starts.
reset_case
ln -s "$temporary/missing" "$HOME/.config/dotfiles/profiles.d/broken"
expect_failure "$public_repo/private_dot_local/bin/executable_dotfiles-sync" apply
log=("$XDG_CACHE_HOME"/dotfiles-sync/*.log)
grep -q ' RUN_END status=failure exit_code=1' "${log[0]}"
if grep -q ' COMMAND_START ' "${log[0]}"; then exit 1; fi
rm "$HOME/.config/dotfiles/profiles.d/broken"

# No-argument sync publishes every repo before applying any repo, in one log.
reset_case
bash "$public_repo/private_dot_local/bin/executable_dotfiles-sync"
printf 'public/publish.sh\nprivate/publish.sh\npublic/apply.sh\nprivate/apply.sh\n' > "$temporary/expected"
diff -u "$temporary/expected" "$TRACE"
logs=("$XDG_CACHE_HOME"/dotfiles-sync/*.log)
test "${#logs[@]}" -eq 1
grep -q ' RUN_START action=full .*trigger=manual' "${logs[0]}"
test "$(grep -c ' PHASE_END .*status=success' "${logs[0]}")" -eq 2
test "$(grep -c ' COMMAND_START ' "${logs[0]}")" -eq 4

# Missing apply scripts block publishing before any repository changes occur.
reset_case
mv "$temporary/private/apply.sh" "$temporary/private/apply.sh.saved"
expect_failure "$public_repo/private_dot_local/bin/executable_dotfiles-sync"
test ! -s "$TRACE"
mv "$temporary/private/apply.sh.saved" "$temporary/private/apply.sh"

# Automatic full cycles have one log and an explicit origin label.
reset_case
mkdir -p "$HOME/.local/bin" "$temporary/runtime"
export XDG_RUNTIME_DIR="$temporary/runtime"
cp "$public_repo/private_dot_local/bin/executable_dotfiles-sync" "$HOME/.local/bin/dotfiles-sync"
chmod +x "$HOME/.local/bin/dotfiles-sync"
bash "$public_repo/private_dot_local/bin/executable_dotfiles-auto-sync"
logs=("$XDG_CACHE_HOME"/dotfiles-sync/*.log)
test "${#logs[@]}" -eq 1
diff -u "$temporary/expected" "$TRACE"
for log in "${logs[@]}"; do
  grep -q ' RUN_START .*trigger=automatic' "$log"
  grep -q ' RUN_START action=full ' "$log"
  grep -q ' RUN_END status=success exit_code=0' "$log"
done

# A failed automatic publish never proceeds to apply.
reset_case
export ACTION_FAIL=23
expect_failure "$public_repo/private_dot_local/bin/executable_dotfiles-auto-sync"
assert_absent 'apply.sh'
log=("$XDG_CACHE_HOME"/dotfiles-sync/*.log)
grep -q ' PHASE_END action=publish status=failure exit_code=23' "${log[0]}"
if grep -q ' PHASE_START action=apply' "${log[0]}"; then exit 1; fi
unset ACTION_FAIL

# Overlap skips still run no repository commands (reported in the journal).
reset_case
flock "$XDG_RUNTIME_DIR/dotfiles-auto-sync.lock" \
  bash "$public_repo/private_dot_local/bin/executable_dotfiles-auto-sync"
test ! -s "$TRACE"

# Timer commands save the mode without running a sync in the caller.
sync="$public_repo/private_dot_local/bin/executable_dotfiles-sync"
auto_sync="$public_repo/private_dot_local/bin/executable_dotfiles-auto-sync"
reset_case
bash "$sync" auto enable
test "$(cat "$XDG_CONFIG_HOME/dotfiles/auto-sync-mode")" = apply
grep -qx 'systemctl --user enable --now dotfiles-auto-sync.timer' "$TRACE"
assert_absent '\.sh$'

reset_case
bash "$auto_sync"
printf 'public/apply.sh\nprivate/apply.sh\n' > "$temporary/expected"
diff -u "$temporary/expected" "$TRACE"

reset_case
bash "$sync" auto enable full
bash "$sync" auto disable
grep -qx 'systemctl --user disable --now dotfiles-auto-sync.timer' "$TRACE"
bash "$sync" auto enable
bash "$sync" auto status > "$temporary/output"
grep -qx 'Automatic sync mode: full' "$temporary/output"
grep -q '^systemctl --user show dotfiles-auto-sync.timer ' "$TRACE"
expect_failure "$sync" auto enable invalid
test "$(cat "$XDG_CONFIG_HOME/dotfiles/auto-sync-mode")" = full

reset_case
bash "$auto_sync"
printf 'public/publish.sh\nprivate/publish.sh\npublic/apply.sh\nprivate/apply.sh\n' > "$temporary/expected"
diff -u "$temporary/expected" "$TRACE"
echo 'PASS: dotfiles-sync discovery, actions, and failure handling'
echo 'PASS: sync logs, automatic mode, and timer controls'
