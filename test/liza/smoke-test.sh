#!/bin/bash
# Runs in the liza Feature's toolchain scenario, from its fixture repo:
# activates a throwaway clone of HEAD and checks that activation stays
# local-scope and idempotent, that a failed init leaves the committed settings
# alone, that a linked worktree isn't activated, and that liza-deactivate
# undoes activation. --tools removes only the context7 registration activation
# made, and leaves disabledMcpServers alone.

set -uo pipefail
# A shell that loaded the toolchain has its gates; stubbed runs get only those
# a check writes. The shim reloads the real ones for real runs.
for gate in $(compgen -e | grep '^LIZA_ENABLE_'); do unset "$gate"; done

liza_dir=/usr/local/share/enchantments/liza
shim=$liza_dir/shim.sh
if ! grep -qF "$shim" "$(command -v liza)" 2>/dev/null; then
  echo "liza on PATH is not the liza Feature's wrapper; rebuild the" \
    "container." >&2
  exit 1
fi

repo=$(git rev-parse --show-toplevel) || exit 1
clone=$(mktemp -d) || exit 1
stub_home=$(mktemp -d) || exit 1
trap 'rm -rf "$clone" "$stub_home"' EXIT
git clone -q "$repo" "$clone" && cd "$clone" || exit 1

failures=0
check() { # description  command...
  if "${@:2}" >/dev/null 2>&1 </dev/null; then echo "ok    $1"; else
    echo "FAIL  $1"
    failures=$((failures + 1))
  fi
}

# Failure paths first, on the untouched clone, with personal local settings to
# protect. Snapshots live under .git/ so they never show in the git status
# checks.
personal_copy="$clone/.git/personal-settings.local.json"
echo '{"permissions":{"allow":["Bash(echo:*)"]}}' >.claude/settings.local.json
cp .claude/settings.local.json "$personal_copy"

touch .claude/settings.json.liza-shim-held
liza init --claude --yes </dev/null >/dev/null 2>&1
held_rc=$?
rm .claude/settings.json.liza-shim-held
check "init refuses while a held settings file exists" test "$held_rc" -eq 75
check "committed settings.json untouched after the refusal" \
  git diff --quiet -- .claude/settings.json

# Stubbed runs use $stub_home as HOME, so a stub script stands in for Liza's
# init.
stub="$stub_home/.liza/libexec/liza"
mkdir -p "$(dirname "$stub")" "$stub_home/.claude"
# The stub runs the script on stdin. In it, `settings <jq filter>` edits
# settings.json as init's merge does, and $hook is a filter adding one Liza-like
# hook.
stub_liza() {
  {
    cat <<'EOF'
#!/bin/sh
settings() {
  [ -f .claude/settings.json ] || echo '{}' >.claude/settings.json
  jq "$1" .claude/settings.json >.claude/t.json \
    && mv .claude/t.json .claude/settings.json
}
hook='.hooks.SessionStart = [{hooks: [{type: "command", command: "s"}]}]'
EOF
    cat
  } >"$stub"
  chmod +x "$stub"
}
# A fresh clone of HEAD with empty local settings; prints its path.
stub_clone() { # name
  git clone -q "$repo" "$stub_home/$1" \
    && echo '{}' >"$stub_home/$1/.claude/settings.local.json" \
    && echo "$stub_home/$1"
}
stub_init() { # clone more-init-args...
  (cd "$1" && HOME="$stub_home" bash "$shim" init --claude --yes "${@:2}" \
    </dev/null >/dev/null)
}
stub_deactivate() { # clone
  (cd "$1" && HOME="$stub_home" bash "$liza_dir/deactivate.sh")
}

# Liza reads its provider catalog at the pinned release's commit, unless you
# name another.
# shellcheck disable=SC2016 # the stub expands it
echo 'echo "$LIZA_PROVIDER_CATALOG_URL"' | stub_liza
pinned_catalog=https://raw.githubusercontent.com/liza-mas/liza
pinned_catalog+=/$(sed -n "s/^LIZA_COMMIT='\(.*\)'$/\1/p" "$liza_dir/pins.sh")
pinned_catalog+=/provider-catalog.yaml
catalog_url() { # [url]
  LIZA_PROVIDER_CATALOG_URL=${1:-} HOME="$stub_home" bash "$shim" \
    providers list </dev/null
}
check "liza reads the pinned release's provider catalog" \
  test "$(catalog_url)" = "$pinned_catalog"
check "or the one you name" \
  test "$(catalog_url https://example.com/c.yaml)" = https://example.com/c.yaml

for scenario in "fails:exit 1" \
  "truncates the settings:printf '{\"hooks\":' >.claude/settings.json" \
  "empties the hooks:echo '{\"hooks\":{\"SessionStart\":[]}}' \
    >.claude/settings.json" \
  "skips the merge:true" \
  "merges then fails:settings \"\$hook\"; exit 1"; do
  name=${scenario%%:*}
  echo "${scenario#*:}" | stub_liza
  stub_init "$clone" 2>/dev/null
  stub_rc=$?
  check "init exits non-zero when liza $name" test "$stub_rc" -ne 0
  check "local settings intact when liza $name" \
    cmp -s .claude/settings.local.json "$personal_copy"
  check "committed settings.json untouched when liza $name" \
    git diff --quiet -- .claude/settings.json
  check "no contract linked when liza $name" \
    test ! -e CLAUDE.local.md -a ! -L CLAUDE.local.md
done
# An init that overwrites a user's file and then fails leaves that file as it
# was.
mkdir -p .claude/hooks
echo "user file" >.claude/hooks/user.sh
printf 'echo liza >.claude/hooks/user.sh\nexit 1\n' | stub_liza
stub_init "$clone" 2>"$clone/.git/partial.err"
partial_rc=$?
liza_git_dir=$(git rev-parse --git-path liza)
replaced_dir="$liza_git_dir/replaced"
check "init that fails after overwriting a user file exits non-zero" \
  test "$partial_rc" -ne 0
check "and puts the user file back" \
  test "$(cat .claude/hooks/user.sh)" = "user file"
check "and keeps what it replaced, named" \
  test "$(cat "$replaced_dir/.claude/hooks/user.sh" 2>/dev/null)" = liza \
  -a -n "$(grep -F "$replaced_dir" "$clone/.git/partial.err")"
rm -rf -- "$liza_git_dir"

# The same when init is interrupted (the whole process group, as Ctrl-C would
# be). Run from a subshell: bash starts a background simple command with
# SIGINT ignored, and the shim couldn't trap it.
echo "user file" >.claude/hooks/user.sh
printf 'echo liza >.claude/hooks/user.sh\nsleep 30\n' | stub_liza
(HOME="$stub_home" exec setsid bash "$shim" init --claude --yes </dev/null \
  >/dev/null 2>"$clone/.git/interrupt.err") &
shim_pid=$!
for _ in $(seq 50); do
  [ "$(cat .claude/hooks/user.sh)" = liza ] && break
  sleep 0.1
done
check "the stub overwrote the user file before the interrupt" \
  test "$(cat .claude/hooks/user.sh)" = liza
kill -INT -- "-$shim_pid"
wait "$shim_pid"
interrupt_rc=$?
check "interrupted init exits 130" test "$interrupt_rc" -eq 130
check "and puts the user file back" \
  test "$(cat .claude/hooks/user.sh)" = "user file"
check "and doesn't report it unrestored or keep its copy" \
  test -z "$(grep -F "could not restore" "$clone/.git/interrupt.err")" \
  -a ! -e "$liza_git_dir/originals/.claude/hooks/user.sh"
check "and releases the lock and the committed settings" \
  test ! -e .claude/.liza-shim.lock -a ! -e .claude/settings.json.liza-shim-held
rm -rf -- "$liza_git_dir"
rm -f .claude/hooks/user.sh && rmdir .claude/hooks
check "git status clean after the failures" test -z "$(git status --porcelain)"

# Liza's init links the contract at ~/.claude/CLAUDE.md, or at the repo-root
# CLAUDE.md when ~/.claude/CLAUDE.md is taken, before a settings merge that can
# fail. The stub places both.
links_clone=$(stub_clone failed-links)
rm "$links_clone/CLAUDE.md"
# shellcheck disable=SC2016 # expanded by the stub
printf '%s\n' 'ln -s "$HOME/.liza/CORE.md" CLAUDE.md' \
  'ln -s "$HOME/.liza/CORE.md" "$HOME/.claude/CLAUDE.md"' 'exit 1' | stub_liza
stub_init "$links_clone" 2>/dev/null
check "a failed init leaves no contract link at CLAUDE.md" \
  test ! -L "$links_clone/CLAUDE.md"
check "or at ~/.claude/CLAUDE.md" test ! -L "$stub_home/.claude/CLAUDE.md"
# Links that were there before init are the user's: a failed init keeps them.
ln -s "$stub_home/.liza/CORE.md" "$links_clone/CLAUDE.md"
ln -s "$stub_home/.liza/CORE.md" "$stub_home/.claude/CLAUDE.md"
stub_init "$links_clone" 2>/dev/null
check "a failed init keeps the contract links that were there before it" \
  test "$(readlink "$links_clone/CLAUDE.md")" = "$stub_home/.liza/CORE.md" \
  -a "$(readlink "$stub_home/.claude/CLAUDE.md")" = "$stub_home/.liza/CORE.md"
rm -f "$stub_home/.claude/CLAUDE.md"

# Ignored files where activation writes are backed up; ignored files elsewhere
# aren't.
ignored=$(stub_clone ignored)
mkdir -p "$ignored/.claude/workspace/plan" "$ignored/.claude/hooks/sub" \
  "$ignored/.claude/skills/real"
echo notes >"$ignored/.claude/workspace/plan/notes.md"
echo notes >"$ignored/.claude/workspace/notes.md"
echo /.claude/workspace/ >>"$ignored/.git/info/exclude"
# The shim replaces a symlink of the user's where it links a skill, and leaves
# a real skill folder alone.
mkdir -p "$stub_home/.liza/skills/stub-skill"
touch "$stub_home/.liza/skills/stub-skill/SKILL.md"
ln -s user-skill "$ignored/.claude/skills/stub-skill"
echo notes >"$ignored/.claude/skills/real/SKILL.md"
echo /.claude/skills/ >>"$ignored/.git/info/exclude"
# Nor are those in other providers' folders outside the paths init writes.
mkdir -p "$ignored/.opencode/node_modules/x" "$ignored/.github/workflows"
echo notes >"$ignored/.opencode/node_modules/x/index.js"
echo notes >"$ignored/.github/workflows/x.yml"
printf '%s\n' /.opencode/node_modules/ /.github/workflows/ \
  >>"$ignored/.git/info/exclude"
init_paths=(.user-tool.yaml .claude/notes.md .claude/hooks/user.sh
  .claude/hooks/sub/x.sh .codex/hooks.json .codex/hooks/user.sh
  .cursor/hooks.json .opencode/tools/exec.ts .copilot/hooks/user.sh
  .github/hooks/liza.json .windsurf/rules/liza.md)
for rel in "${init_paths[@]}"; do
  mkdir -p "$ignored/$(dirname "$rel")"
  echo "user file" >"$ignored/$rel"
  echo "/$rel" >>"$ignored/.git/info/exclude"
done
# A name that isn't valid UTF-8 is left out, whatever the caller's locale,
# though the stub overwrites it.
odd=$'odd\xffname'
echo "user file" >"$ignored/$odd"
# Copies of files init leaves alone are dropped after it, so the stub looks
# while it runs.
stub_liza <<'EOF'
settings "$hook"
[ -e .git/liza/originals/.claude/workspace ] && touch .git/workspace-copied
[ -e .git/liza/originals/.claude/skills/real ] && touch .git/real-copied
for rest in .opencode/node_modules .github/workflows; do
  [ -e ".git/liza/originals/$rest" ] && touch .git/provider-rest-copied
done
[ -e ".git/liza/originals/$ODD" ] && touch .git/odd-copied
printf '%s\n' "$INIT_PATHS" | while IFS= read -r rel; do
  echo liza >"$rel"
done
EOF
ignored_init() {
  LC_ALL=C ODD=$odd INIT_PATHS=$(printf '%s\n' "${init_paths[@]}" "$odd") \
    stub_init "$ignored" 2>/dev/null
}
ignored_init
ignored_rc=$?
check "init succeeds with ignored files" test "$ignored_rc" -eq 0
for rel in "${init_paths[@]}"; do
  check "an ignored $rel init overwrites is backed up" \
    test "$(cat "$ignored/.git/liza/originals/$rel")" = "user file"
done
check "an ignored skill link the shim replaces is backed up" \
  test "$(readlink "$ignored/.git/liza/originals/.claude/skills/stub-skill")" \
  = user-skill
check "ignored files outside init's paths aren't" \
  test ! -e "$ignored/.git/workspace-copied"
check "nor are files inside a real skill folder" \
  test ! -e "$ignored/.git/real-copied"
check "nor are other providers' files outside init's paths" \
  test ! -e "$ignored/.git/provider-rest-copied"
check "nor is a file whose name isn't valid UTF-8" \
  test ! -e "$ignored/.git/odd-copied"
ignored_init
ignored_rc=$?
check "and init runs again over it" test "$ignored_rc" -eq 0
stub_deactivate "$ignored" 2>/dev/null
for rel in "${init_paths[@]}"; do
  check "deactivation puts the ignored $rel back" \
    test "$(cat "$ignored/$rel")" = "user file"
done
check "and the ignored skill link" \
  test "$(readlink "$ignored/.claude/skills/stub-skill")" = user-skill
rm -r -- "$stub_home/.liza/skills"

# With --codex, --cursor, --opencode, --copilot or --provider devin, init
# writes to other providers' folders: a user's untracked files there are
# backed up, and deactivation puts them back and removes the files init
# created where git ignores them.
providers=$(stub_clone providers)
provider_paths=(.codex/config.toml .codex/hooks/git-guard.sh
  .cursor/hooks.json .opencode/tools/exec.ts .copilot/hooks/git-guard.sh
  .github/hooks/liza.json)
for rel in "${provider_paths[@]}"; do
  mkdir -p "$providers/$(dirname "$rel")"
  echo "user file" >"$providers/$rel"
done
created=(.opencode/plugins/liza.ts .windsurf/rules/liza.md)
for rel in "${created[@]}"; do
  mkdir -p "$providers/$(dirname "$rel")"
done
printf '%s\n' /.opencode/plugins/ /.windsurf/ >>"$providers/.git/info/exclude"
stub_liza <<'EOF'
settings "$hook"
printf '%s\n' "$INIT_PATHS" | while IFS= read -r rel; do
  echo liza >"$rel"
done
EOF
INIT_PATHS=$(printf '%s\n' "${provider_paths[@]}" "${created[@]}") \
  stub_init "$providers" 2>/dev/null
providers_rc=$?
check "init over the user's provider files succeeds" \
  test "$providers_rc" -eq 0
for rel in "${provider_paths[@]}"; do
  check "the user's $rel is backed up" \
    test "$(cat "$providers/.git/liza/originals/$rel")" = "user file"
done
stub_deactivate "$providers" 2>/dev/null
for rel in "${provider_paths[@]}"; do
  check "deactivation puts the user's $rel back" \
    test "$(cat "$providers/$rel")" = "user file"
done
for rel in "${created[@]}"; do
  check "and removes the ignored $rel init created" \
    test ! -e "$providers/$rel"
done

# A backup interrupted before init runs leaves no copies and no locks.
term=$(stub_clone term)
echo "user policy" >"$term/.bash-policy.yaml"
mkdir -p "$stub_home/term-bin"
# shellcheck disable=SC2016 # expanded by the stub
printf '#!/bin/sh\nkill -TERM "$PPID"\nexec %s "$@"\n' "$(command -v cp)" \
  >"$stub_home/term-bin/cp"
chmod +x "$stub_home/term-bin/cp"
(cd "$term" && HOME="$stub_home" PATH="$stub_home/term-bin:$PATH" \
  bash "$shim" init --claude --yes </dev/null >/dev/null 2>&1)
term_rc=$?
check "a backup interrupted before init exits 130" test "$term_rc" -eq 130
check "and leaves no copies" test ! -e "$term/.git/liza/originals"
check "and releases the lock" test ! -e "$term/.claude/.liza-shim.lock"

# So does a failed copy, which stops init.
cpfail=$(stub_clone cpfail)
echo "user policy" >"$cpfail/.bash-policy.yaml"
mkdir -p "$stub_home/fail-bin"
printf '#!/bin/sh\nexit 1\n' >"$stub_home/fail-bin/cp"
chmod +x "$stub_home/fail-bin/cp"
(cd "$cpfail" && HOME="$stub_home" PATH="$stub_home/fail-bin:$PATH" \
  bash "$shim" init --claude --yes </dev/null >/dev/null 2>&1)
cpfail_rc=$?
check "a backup whose copy fails exits 1" test "$cpfail_rc" -eq 1
check "and leaves no copies" test ! -e "$cpfail/.git/liza/originals"
check "and releases the lock" test ! -e "$cpfail/.claude/.liza-shim.lock"

# A backup killed mid-copy leaves no partial copy to stop the next run.
killed=$(stub_clone killed)
echo "user policy" >"$killed/.bash-policy.yaml"
mkdir -p "$stub_home/kill-bin"
# shellcheck disable=SC2016 # expanded by the stub
printf '#!/bin/sh\nfor last; do :; done\necho partial >"$last"\n%s\n' \
  'kill -KILL "$PPID"' >"$stub_home/kill-bin/cp"
chmod +x "$stub_home/kill-bin/cp"
(cd "$killed" && HOME="$stub_home" PATH="$stub_home/kill-bin:$PATH" \
  bash "$shim" init --claude --yes </dev/null >/dev/null) 2>/dev/null
check "a backup killed mid-copy leaves only the unfinished copy" \
  test -e "$killed/.git/liza/originals/.bash-policy.yaml.liza-tmp" \
  -a ! -e "$killed/.git/liza/originals/.bash-policy.yaml"
rmdir "$killed/.claude/.liza-shim.lock"
stub_liza <<'EOF'
settings "$hook"
EOF
stub_init "$killed" 2>/dev/null
killed_rc=$?
check "init runs again after a backup killed mid-copy" test "$killed_rc" -eq 0

# A settings swap interrupted before init leaves both settings files as they
# were, whichever step the interrupt lands at. The backup's copy is killed
# before it writes, as Ctrl-C can kill it; a move completes.
mkdir -p "$stub_home/swap-bin"
cat >"$stub_home/swap-bin/cp" <<EOF
#!/bin/sh
case "\$*" in \$SWAP_STEP) kill -TERM "\$PPID"; exit 1 ;; esac
exec $(command -v cp) "\$@"
EOF
cat >"$stub_home/swap-bin/mv" <<EOF
#!/bin/sh
case "\$*" in \$SWAP_STEP) kill -TERM "\$PPID" ;; esac
exec $(command -v mv) "\$@"
EOF
chmod +x "$stub_home/swap-bin/cp" "$stub_home/swap-bin/mv"
for step in "the backup:*.liza-shim-backup" \
  "the move aside:*/settings.json *.liza-shim-held" \
  "the move in:*/settings.local.json */settings.json" \
  "the move aside with no local file:*/settings.json *.liza-shim-held"; do
  name=${step%%:*}
  swap=$(stub_clone "swap-${name// /-}")
  if [[ $name == *"no local file" ]]; then
    rm "$swap/.claude/settings.local.json"
  else
    echo '{"mine":true}' >"$swap/.claude/settings.local.json"
    cp "$swap/.claude/settings.local.json" "$swap/.git/settings-before"
  fi
  (cd "$swap" && HOME="$stub_home" PATH="$stub_home/swap-bin:$PATH" \
    SWAP_STEP=${step#*:} bash "$shim" init --claude --yes </dev/null \
    >/dev/null 2>&1)
  swap_rc=$?
  check "a settings swap interrupted at $name exits 130" \
    test "$swap_rc" -eq 130
  if [ -f "$swap/.git/settings-before" ]; then
    check "and leaves the local settings as they were" \
      cmp -s "$swap/.claude/settings.local.json" "$swap/.git/settings-before"
  else
    check "and leaves no local settings" \
      test ! -e "$swap/.claude/settings.local.json"
  fi
  check "and the committed settings.json" \
    git -C "$swap" diff --quiet -- .claude/settings.json
  check "and leaves no held settings, backup or lock" \
    test ! -e "$swap/.claude/settings.json.liza-shim-held" \
    -a ! -e "$swap/.claude/settings.local.json.liza-shim-backup" \
    -a ! -e "$swap/.claude/.liza-shim.lock"
done

# Copies no record lists, left by an interrupted activation, make init refuse
# when they differ from their files, naming them all, before it copies
# anything. One matching its file doesn't.
leftover=$(stub_clone leftover)
left_originals=$leftover/.git/liza/originals
mkdir -p "$leftover/.claude/hooks" "$left_originals/.claude/hooks"
echo liza >"$leftover/.bash-policy.yaml"
echo "user policy" >"$left_originals/.bash-policy.yaml"
echo liza >"$leftover/.claude/hooks/user.sh"
echo "user hook" >"$left_originals/.claude/hooks/user.sh"
ln -s liza "$leftover/.claude/hooks/link.sh"
ln -s user "$left_originals/.claude/hooks/link.sh"
echo "user notes" >"$leftover/.claude/notes.md"
echo "user notes" >"$left_originals/.claude/notes.md"
echo "user notes" >"$leftover/.agent-notes.md"
echo partial >"$left_originals/.agent-notes.md.liza-tmp"
stub_liza <<'EOF'
settings "$hook"
echo liza >.bash-policy.yaml
EOF
LIZA_SHIM_REFUSAL=$stub_home/leftover.refusal stub_init "$leftover" 2>/dev/null
leftover_rc=$?
check "init refuses while copies no record lists differ from their files" \
  test "$leftover_rc" -eq 75
check "and keeps those copies" \
  test "$(cat "$left_originals/.bash-policy.yaml")" = "user policy" \
  -a "$(cat "$left_originals/.claude/hooks/user.sh")" = "user hook" \
  -a "$(readlink "$left_originals/.claude/hooks/link.sh")" = user
refusal=$(cat "$stub_home/leftover.refusal" 2>/dev/null)
check "and names them all" \
  test -z "${refusal##*"$left_originals/.bash-policy.yaml"*}" \
  -a -z "${refusal##*"$left_originals/.claude/hooks/user.sh"*}" \
  -a -z "${refusal##*"$left_originals/.claude/hooks/link.sh"*}"
check "but not the one matching its file" \
  test -n "${refusal##*"$left_originals/.claude/notes.md"*}"
check "and copies nothing" test ! -e "$left_originals/.agent-notes.md"
check "and releases the lock" test ! -e "$leftover/.claude/.liza-shim.lock"
# Once the copies are moved out, the empty folders and the unfinished copy
# left in originals/ don't stop init.
(cd "$left_originals" && rm -- .bash-policy.yaml .claude/notes.md \
  .claude/hooks/user.sh .claude/hooks/link.sh)
stub_init "$leftover" 2>/dev/null
moved_rc=$?
check "init runs once the copies are moved out" test "$moved_rc" -eq 0

# Leftover copies matching their files don't stop init, which backs the files
# up over them.
matching=$(stub_clone matching)
match_originals=$matching/.git/liza/originals
mkdir -p "$match_originals/.claude"
for rel in .user-tool.yaml .claude/notes.md; do
  echo "user file" >"$matching/$rel"
  echo "user file" >"$match_originals/$rel"
done
chmod 640 "$matching/.user-tool.yaml"
chmod 600 "$match_originals/.user-tool.yaml"
ln -s target "$matching/.claude/link"
ln -s target "$match_originals/.claude/link"
# Copies a killed backup didn't finish, of a file init may write and of one
# since removed.
echo partial >"$match_originals/.claude/notes.md.liza-tmp"
echo partial >"$match_originals/gone.md.liza-tmp"
stub_liza <<'EOF'
settings "$hook"
echo liza >.user-tool.yaml
EOF
stub_init "$matching" 2>/dev/null
matching_rc=$?
check "init goes ahead over copies matching their files" \
  test "$matching_rc" -eq 0
check "and keeps the copy of the file it overwrote" \
  test "$(cat "$match_originals/.user-tool.yaml")" = "user file"
check "and drops the copies of the files it left alone" \
  test ! -e "$match_originals/.claude/notes.md" \
  -a ! -L "$match_originals/.claude/link" \
  -a ! -e "$match_originals/.claude/notes.md.liza-tmp"
stub_deactivate "$matching" 2>/dev/null
check "deactivation puts the overwritten file back, with its mode" \
  test "$(cat "$matching/.user-tool.yaml")" = "user file" \
  -a "$(stat -c %a "$matching/.user-tool.yaml")" = 640
check "and puts no unfinished copy beside its file" \
  test ! -e "$matching/gone.md.liza-tmp.pre-liza"

# A clone's edits to .bash-policy.yaml, which `--yes` lets init replace, are
# merged with what Liza changed since the last activation, or kept with Liza's
# version beside them when the two conflict.
policy=$(stub_clone policy)
liza_policy="$stub_home/liza-policy"
lines() { printf '%s\n' "$@"; }
stub_liza <<EOF
settings "\$hook"
cp "$liza_policy" .bash-policy.yaml
EOF
lines a b c d e >"$liza_policy"
stub_init "$policy" 2>/dev/null
lines mine b c d e >"$policy/.bash-policy.yaml"
stub_init "$policy" 2>"$stub_home/policy.err"
check "re-activation keeps the clone's edit to a file Liza created" \
  test "$(cat "$policy/.bash-policy.yaml")" = "$(lines mine b c d e)" \
  -a ! -e "$policy/.bash-policy.yaml.liza" -a ! -s "$stub_home/policy.err"
lines a b c d e2 >"$liza_policy"
stub_init "$policy" 2>/dev/null
check "and merges what Liza changed since" \
  test "$(cat "$policy/.bash-policy.yaml")" = "$(lines mine b c d e2)"
lines a3 b c d e2 >"$liza_policy"
stub_init "$policy" 2>"$stub_home/policy.err"
check "a conflicting change keeps the clone's version" \
  test "$(cat "$policy/.bash-policy.yaml")" = "$(lines mine b c d e2)"
check "and puts Liza's beside it, named" \
  test "$(cat "$policy/.bash-policy.yaml.liza")" = "$(lines a3 b c d e2)" \
  -a -n "$(grep -F .bash-policy.yaml.liza "$stub_home/policy.err")"
stub_init "$policy" 2>"$stub_home/policy.err"
check "the next activation with the same output merges cleanly" \
  test "$(cat "$policy/.bash-policy.yaml")" = "$(lines mine b c d e2)" \
  -a ! -s "$stub_home/policy.err"
check "and git status stays clean" \
  test -z "$(git -C "$policy" status --porcelain)"
lines a3 b c d e4 >"$liza_policy"
stub_init "$policy" 2>/dev/null
check "a later clean merge drops Liza's outdated version" \
  test "$(cat "$policy/.bash-policy.yaml")" = "$(lines mine b c d e4)" \
  -a ! -e "$policy/.bash-policy.yaml.liza"
stub_deactivate "$policy" 2>"$stub_home/policy.err"
check "deactivation keeps the merged file, named" \
  test "$(cat "$policy/.bash-policy.yaml")" = "$(lines mine b c d e4)" \
  -a -n "$(grep -F "$policy/.bash-policy.yaml" "$stub_home/policy.err")"
check "and removes Liza's version and the stored ones" \
  test ! -e "$policy/.bash-policy.yaml.liza" -a ! -e "$policy/.git/liza"
# A file Liza created and the clone never edited still goes, whatever Liza
# changed in it since.
unedited=$(stub_clone unedited-policy)
lines a b c d e >"$liza_policy"
stub_init "$unedited" 2>/dev/null
lines a b c d e2 >"$liza_policy"
stub_init "$unedited" 2>/dev/null
stub_deactivate "$unedited" 2>/dev/null
check "deactivation removes a merged file the clone never edited" \
  test ! -e "$unedited/.bash-policy.yaml"
# A merged file of the clone's own from before Liza is kept too, with that
# original beside it.
own_policy=$(stub_clone own-policy)
lines mine b c d e >"$own_policy/.bash-policy.yaml"
lines a b c d e >"$liza_policy"
stub_init "$own_policy" 2>/dev/null
lines a b c d e2 >"$liza_policy"
stub_init "$own_policy" 2>/dev/null
stub_deactivate "$own_policy" 2>/dev/null
check "deactivation keeps the clone's own merged file, original beside it" \
  test "$(cat "$own_policy/.bash-policy.yaml")" = "$(lines mine b c d e2)" \
  -a "$(cat "$own_policy/.bash-policy.yaml.pre-liza")" = "$(lines mine b c d e)"

# A clone's own .claudeignore from before Liza has no merge base: it's kept,
# with Liza's version beside it.
own=$(stub_clone own-claudeignore)
echo "user ignore" >"$own/.claudeignore"
stub_liza <<'EOF'
settings "$hook"
echo liza >.claudeignore
EOF
stub_init "$own" 2>"$stub_home/own.err"
check "a clone's own .claudeignore is kept" \
  test "$(cat "$own/.claudeignore")" = "user ignore"
check "and Liza's goes beside it, named" \
  test "$(cat "$own/.claudeignore.liza")" = liza \
  -a -n "$(grep -F .claudeignore.liza "$stub_home/own.err")"
stub_deactivate "$own" 2>/dev/null
check "deactivation leaves it and removes Liza's and the stored versions" \
  test "$(cat "$own/.claudeignore")" = "user ignore" \
  -a ! -e "$own/.claudeignore.liza" -a ! -e "$own/.git/liza"

# A failed init puts back the clone's edit to a file Liza created, and keeps
# what it wrote over it, named.
failed_clone=$(stub_clone failed-policy)
stub_liza <<'EOF'
settings "$hook"
echo liza >.bash-policy.yaml
EOF
stub_init "$failed_clone" 2>/dev/null
echo mine >"$failed_clone/.bash-policy.yaml"
printf 'echo liza-2 >.bash-policy.yaml\nexit 1\n' | stub_liza
stub_init "$failed_clone" 2>"$stub_home/failed.err"
failed_replaced="$failed_clone/.git/liza/replaced"
check "a failed init puts back the clone's edit to a file Liza created" \
  test "$(cat "$failed_clone/.bash-policy.yaml")" = mine
check "and keeps what it replaced, named" \
  test "$(cat "$failed_replaced/.bash-policy.yaml" 2>/dev/null)" = liza-2 \
  -a -n "$(grep -F "$failed_replaced" "$stub_home/failed.err")"
# The same when init is interrupted, and the held copy goes.
rm -rf -- "$failed_replaced"
printf 'echo liza-3 >.bash-policy.yaml\nsleep 30\n' | stub_liza
(cd "$failed_clone" && HOME="$stub_home" exec setsid bash "$shim" init \
  --claude --yes </dev/null >/dev/null 2>"$stub_home/failed.err") &
shim_pid=$!
for _ in $(seq 50); do
  [ "$(cat "$failed_clone/.bash-policy.yaml")" = liza-3 ] && break
  sleep 0.1
done
check "the stub overwrote the clone's edit before the interrupt" \
  test "$(cat "$failed_clone/.bash-policy.yaml")" = liza-3
kill -INT -- "-$shim_pid"
wait "$shim_pid"
check "an interrupted init puts back the clone's edit too" \
  test "$(cat "$failed_clone/.bash-policy.yaml")" = mine \
  -a "$(cat "$failed_replaced/.bash-policy.yaml" 2>/dev/null)" = liza-3
check "and drops the held copy" \
  test ! -e "$failed_clone/.git/liza/clone-versions" \
  -a -z "$(grep "could not" "$stub_home/failed.err")"

# A clone activated by an earlier Feature version has no stored base: a file
# the record shows Liza wrote, and the clone never edited, takes Liza's new
# version, and deactivation still removes it.
upgraded=$(stub_clone upgraded-policy)
stub_liza <<EOF
settings "\$hook"
cp "$liza_policy" .bash-policy.yaml
EOF
lines a b c d e >"$liza_policy"
stub_init "$upgraded" 2>/dev/null
rm -rf -- "$upgraded/.git/liza/liza-versions"
lines a b c d e2 >"$liza_policy"
stub_init "$upgraded" 2>"$stub_home/upgraded.err"
check "a file Liza wrote, unedited, with no stored base takes Liza's change" \
  test "$(cat "$upgraded/.bash-policy.yaml")" = "$(lines a b c d e2)" \
  -a ! -e "$upgraded/.bash-policy.yaml.liza" -a ! -s "$stub_home/upgraded.err"
stub_deactivate "$upgraded" 2>/dev/null
check "and deactivation removes it" test ! -e "$upgraded/.bash-policy.yaml"
# One the clone edited keeps the edit, with Liza's version beside it.
upgraded=$(stub_clone upgraded-edited-policy)
lines a b c d e >"$liza_policy"
stub_init "$upgraded" 2>/dev/null
lines mine b c d e >"$upgraded/.bash-policy.yaml"
rm -rf -- "$upgraded/.git/liza/liza-versions"
lines a b c d e2 >"$liza_policy"
stub_init "$upgraded" 2>"$stub_home/upgraded.err"
check "an edited one with no stored base keeps the clone's edit" \
  test "$(cat "$upgraded/.bash-policy.yaml")" = "$(lines mine b c d e)" \
  -a "$(cat "$upgraded/.bash-policy.yaml.liza")" = "$(lines a b c d e2)" \
  -a -n "$(grep -F .bash-policy.yaml.liza "$stub_home/upgraded.err")"
# A file of the clone's own from before Liza, which the record lists as
# overwritten, takes Liza's change as well when unedited. The merge that
# changes it records it so; then Liza's output goes in its place and the stored
# base goes, as an earlier Feature version left it.
upgraded=$(stub_clone upgraded-own-policy)
lines mine b c d e >"$upgraded/.bash-policy.yaml"
lines a b c d e >"$liza_policy"
stub_init "$upgraded" 2>/dev/null
lines a b c d e2 >"$liza_policy"
stub_init "$upgraded" 2>/dev/null
mv -- "$upgraded/.git/liza/liza-versions/.bash-policy.yaml" \
  "$upgraded/.bash-policy.yaml"
rm -rf -- "$upgraded/.git/liza/liza-versions"
lines a b c d e3 >"$liza_policy"
stub_init "$upgraded" 2>"$stub_home/upgraded.err"
check "the clone's own file Liza overwrote, unedited, takes Liza's change" \
  test "$(cat "$upgraded/.bash-policy.yaml")" = "$(lines a b c d e3)" \
  -a ! -e "$upgraded/.bash-policy.yaml.liza" -a ! -s "$stub_home/upgraded.err"
stub_deactivate "$upgraded" 2>/dev/null
check "and deactivation puts the clone's original back" \
  test "$(cat "$upgraded/.bash-policy.yaml")" = "$(lines mine b c d e)" \
  -a ! -e "$upgraded/.bash-policy.yaml.pre-liza"

# A held copy an interrupted or failed activation left makes init refuse when
# it differs from its file, as a leftover in originals/ does. One matching its
# file doesn't.
held_left=$(stub_clone held-leftover)
held_copies=$held_left/.git/liza/clone-versions
mkdir -p "$held_copies"
echo liza >"$held_left/.bash-policy.yaml"
echo mine >"$held_copies/.bash-policy.yaml"
echo "user ignore" >"$held_left/.claudeignore"
echo "user ignore" >"$held_copies/.claudeignore"
stub_liza <<'EOF'
settings "$hook"
EOF
LIZA_SHIM_REFUSAL=$stub_home/held.refusal stub_init "$held_left" 2>/dev/null
held_left_rc=$?
refusal=$(cat "$stub_home/held.refusal" 2>/dev/null)
check "init refuses while a held copy differs from its file, naming it" \
  test "$held_left_rc" -eq 75 \
  -a "$(cat "$held_copies/.bash-policy.yaml")" = mine \
  -a -z "${refusal##*"$held_copies/.bash-policy.yaml"*}" \
  -a -n "${refusal##*"$held_copies/.claudeignore"*}"
rm -- "$held_copies/.bash-policy.yaml"
stub_init "$held_left" 2>/dev/null
held_left_rc=$?
check "and goes ahead over a matching one, which it drops" \
  test "$held_left_rc" -eq 0 -a ! -e "$held_copies"

# A file init removes, where the clone had edited Liza's, comes back, and
# deactivation keeps it.
removed=$(stub_clone removed-policy)
stub_liza <<'EOF'
settings "$hook"
echo liza >.bash-policy.yaml
EOF
stub_init "$removed" 2>/dev/null
echo mine >"$removed/.bash-policy.yaml"
stub_liza <<'EOF'
settings "$hook"
rm -f .bash-policy.yaml
EOF
stub_init "$removed" 2>/dev/null
check "a file init removes comes back with the clone's edit" \
  test "$(cat "$removed/.bash-policy.yaml" 2>/dev/null)" = mine \
  -a ! -e "$removed/.git/liza/clone-versions"
stub_deactivate "$removed" 2>/dev/null
check "and deactivation keeps it" \
  test "$(cat "$removed/.bash-policy.yaml" 2>/dev/null)" = mine

# A held copy a failed merge write left, which differs from its file, goes
# beside the file at deactivation, named, as an unlisted original does. One
# matching its file goes.
held_deact=$(stub_clone held-deactivation)
stub_liza <<'EOF'
settings "$hook"
echo liza >.bash-policy.yaml
EOF
stub_init "$held_deact" 2>/dev/null
mkdir -p "$held_deact/.git/liza/clone-versions"
echo mine >"$held_deact/.git/liza/clone-versions/.bash-policy.yaml"
echo "user ignore" >"$held_deact/.claudeignore"
echo "user ignore" >"$held_deact/.git/liza/clone-versions/.claudeignore"
stub_deactivate "$held_deact" 2>"$stub_home/held-deact.err"
check "deactivation puts a differing held copy beside its file, named" \
  test "$(cat "$held_deact/.bash-policy.yaml.pre-liza" 2>/dev/null)" = mine \
  -a -n "$(grep -F .bash-policy.yaml.pre-liza "$stub_home/held-deact.err")"
check "and drops a matching one with the rest" \
  test ! -e "$held_deact/.claudeignore.pre-liza" \
  -a ! -e "$held_deact/.git/liza"
# A deactivation killed while saving a <name>.pre-liza leaves no partial copy
# under that name, which would stop its rerun.
pre_kill=$(stub_clone pre-liza-kill)
stub_init "$pre_kill" 2>/dev/null
mkdir -p "$pre_kill/.git/liza/clone-versions" "$stub_home/pre-bin"
echo mine >"$pre_kill/.git/liza/clone-versions/.bash-policy.yaml"
cat >"$stub_home/pre-bin/cp" <<EOF
#!/bin/sh
for last; do :; done
case "\$last" in
  *.pre-liza*) echo partial >"\$last"; kill -KILL "\$PPID" ;;
esac
exec $(command -v cp) "\$@"
EOF
chmod +x "$stub_home/pre-bin/cp"
(cd "$pre_kill" && HOME="$stub_home" PATH="$stub_home/pre-bin:$PATH" \
  bash "$liza_dir/deactivate.sh") 2>/dev/null
check "deactivation killed saving a .pre-liza leaves only the unfinished copy" \
  test -e "$pre_kill/.bash-policy.yaml.pre-liza.liza-tmp" \
  -a ! -e "$pre_kill/.bash-policy.yaml.pre-liza"
# A <name>.pre-liza already there, such as the clone's own file from before
# Liza that deactivation puts back first, is never replaced: a differing held
# copy then stays where it is and deactivation fails, naming both. Once the
# user moves the copy out, a rerun finishes.
held_clash=$(stub_clone held-clash)
stub_liza <<EOF
settings "\$hook"
cp "$liza_policy" .bash-policy.yaml
EOF
lines mine b c d e >"$held_clash/.bash-policy.yaml"
lines a b c d e >"$liza_policy"
stub_init "$held_clash" 2>/dev/null
lines a b c d e2 >"$liza_policy"
stub_init "$held_clash" 2>/dev/null
held_clash_copy=$held_clash/.git/liza/clone-versions/.bash-policy.yaml
mkdir -p "${held_clash_copy%/*}"
lines mine2 b c d e2 >"$held_clash_copy"
lines a b c d e3 >"$held_clash/.bash-policy.yaml"
stub_deactivate "$held_clash" 2>"$stub_home/held-clash.err"
held_clash_rc=$?
check "deactivation keeps a held copy whose .pre-liza exists, and fails" \
  test "$held_clash_rc" -ne 0 \
  -a "$(cat "$held_clash_copy" 2>/dev/null)" = "$(lines mine2 b c d e2)" \
  -a "$(cat "$held_clash/.bash-policy.yaml.pre-liza")" \
  = "$(lines mine b c d e)" \
  -a -n "$(grep -F "$held_clash_copy" "$stub_home/held-clash.err")"
rm -f -- "$held_clash_copy"
check "and a rerun finishes once the copy is moved out" \
  stub_deactivate "$held_clash" 2>/dev/null
check "keeping the .pre-liza it wrote" \
  test "$(cat "$held_clash/.bash-policy.yaml.pre-liza")" \
  = "$(lines mine b c d e)" -a ! -e "$held_clash/.git/liza"
# Nor does the clone's own original replace a .pre-liza an earlier deactivation
# left.
older_pre=$(stub_clone older-pre-liza)
lines mine b c d e >"$older_pre/.bash-policy.yaml"
lines a b c d e >"$liza_policy"
stub_init "$older_pre" 2>/dev/null
lines a b c d e2 >"$liza_policy"
stub_init "$older_pre" 2>/dev/null
echo older >"$older_pre/.bash-policy.yaml.pre-liza"
stub_deactivate "$older_pre" 2>/dev/null
older_pre_rc=$?
check "deactivation leaves an older .pre-liza as it is, and fails" \
  test "$older_pre_rc" -ne 0 \
  -a "$(cat "$older_pre/.bash-policy.yaml.pre-liza")" = older \
  -a -e "$older_pre/.git/liza/originals/.bash-policy.yaml"
# A held copy with no record (a first activation interrupted before writing
# it) goes beside its file too.
held_alone=$(stub_clone held-alone)
mkdir -p "$held_alone/.git/liza/clone-versions"
echo mine >"$held_alone/.git/liza/clone-versions/.bash-policy.yaml"
echo liza >"$held_alone/.bash-policy.yaml"
stub_deactivate "$held_alone" 2>/dev/null
check "deactivation with no record puts a held copy beside its file" \
  test "$(cat "$held_alone/.bash-policy.yaml.pre-liza" 2>/dev/null)" = mine \
  -a ! -e "$held_alone/.git/liza"

# A hold whose copy fails stops init, leaving the clone's file as it was.
hold_fail=$(stub_clone hold-fail)
stub_liza <<'EOF'
settings "$hook"
echo liza >.bash-policy.yaml
EOF
stub_init "$hold_fail" 2>/dev/null
echo mine >"$hold_fail/.bash-policy.yaml"
stub_liza <<'EOF'
settings "$hook"
echo liza-2 >.bash-policy.yaml
EOF
mkdir -p "$stub_home/hold-bin"
cat >"$stub_home/hold-bin/cp" <<EOF
#!/bin/sh
case "\$*" in *clone-versions*) exit 1 ;; esac
exec $(command -v cp) "\$@"
EOF
chmod +x "$stub_home/hold-bin/cp"
(cd "$hold_fail" && HOME="$stub_home" PATH="$stub_home/hold-bin:$PATH" \
  bash "$shim" init --claude --yes </dev/null >/dev/null 2>&1)
hold_fail_rc=$?
check "a hold whose copy fails exits 1 and leaves the file as it was" \
  test "$hold_fail_rc" -eq 1 -a "$(cat "$hold_fail/.bash-policy.yaml")" = mine
# A hold killed mid-copy leaves no partial copy under the final name, which
# would count as a held copy.
hold_kill=$(stub_clone hold-kill)
stub_liza <<'EOF'
settings "$hook"
echo liza >.bash-policy.yaml
EOF
stub_init "$hold_kill" 2>/dev/null
echo mine >"$hold_kill/.bash-policy.yaml"
cat >"$stub_home/hold-bin/cp" <<EOF
#!/bin/sh
for last; do :; done
case "\$last" in
  *clone-versions*) echo partial >"\$last"; kill -KILL "\$PPID" ;;
esac
exec $(command -v cp) "\$@"
EOF
(cd "$hold_kill" && HOME="$stub_home" PATH="$stub_home/hold-bin:$PATH" \
  bash "$shim" init --claude --yes </dev/null >/dev/null) 2>/dev/null
check "a hold killed mid-copy leaves only the unfinished copy" \
  test -e "$hold_kill/.git/liza/clone-versions/.bash-policy.yaml.liza-tmp" \
  -a ! -e "$hold_kill/.git/liza/clone-versions/.bash-policy.yaml"

# When the clone's file can't be written after init, the clone's edit stays in
# clone-versions/, named, and activation still succeeds.
write_fail=$(stub_clone write-fail)
write_held=$write_fail/.git/liza/clone-versions/.bash-policy.yaml
stub_liza <<EOF
settings "\$hook"
cp "$liza_policy" .bash-policy.yaml
EOF
lines a b c d e >"$liza_policy"
stub_init "$write_fail" 2>/dev/null
lines mine b c d e >"$write_fail/.bash-policy.yaml"
lines a b c d e2 >"$liza_policy"
mkdir -p "$stub_home/write-bin"
cat >"$stub_home/write-bin/cp" <<EOF
#!/bin/sh
for last; do :; done
case "\$last" in
  */.git/*) ;;
  */.bash-policy.yaml.liza-tmp) exit 1 ;;
esac
exec $(command -v cp) "\$@"
EOF
chmod +x "$stub_home/write-bin/cp"
write_fail_init() {
  (cd "$write_fail" && HOME="$stub_home" PATH="$stub_home/write-bin:$PATH" \
    bash "$shim" init --claude --yes </dev/null >/dev/null \
    2>"$stub_home/write-fail.err")
}
write_fail_init
write_fail_rc=$?
check "a merge whose result can't be written still activates" \
  test "$write_fail_rc" -eq 0
check "and keeps the clone's edit in clone-versions/, named" \
  test "$(cat "$write_held" 2>/dev/null)" = "$(lines mine b c d e)" \
  -a -n "$(grep -F "$write_held" "$stub_home/write-fail.err")" \
  -a ! -e "$write_fail/.bash-policy.yaml.liza"
# So does a failed init that can't put the clone's edit back.
mv -- "$write_held" "$write_fail/.bash-policy.yaml"
printf 'echo liza-3 >.bash-policy.yaml\nexit 1\n' | stub_liza
write_fail_init
check "a failed init that can't put the clone's edit back keeps it, named" \
  test "$(cat "$write_held" 2>/dev/null)" = "$(lines mine b c d e)" \
  -a -n "$(grep -F "${write_held%/*}" "$stub_home/write-fail.err")"
# And an init that removes the file, when the clone's edit can't go back.
mv -- "$write_held" "$write_fail/.bash-policy.yaml"
stub_liza <<'EOF'
settings "$hook"
rm -f .bash-policy.yaml
EOF
write_fail_init
check "an init that removes the file, if it can't go back, keeps it, named" \
  test "$(cat "$write_held" 2>/dev/null)" = "$(lines mine b c d e)" \
  -a -n "$(grep -F "$write_held" "$stub_home/write-fail.err")"

# The pre-activation state, with a hook of the user's own, for the deactivation
# checks.
exclude_file=$(git rev-parse --git-path info/exclude)
jq '.hooks.PreToolUse = [{matcher: "Bash",
  hooks: [{type: "command", command: "echo mine"}]}]' \
  "$personal_copy" >.claude/settings.local.json
pre_activation="$clone/.git/pre-activation-settings.local.json"
cp .claude/settings.local.json "$pre_activation"
cp "$exclude_file" "$clone/.git/pre-activation-exclude"
files_before=$(git status --porcelain --ignored)
git_files() {
  ls -A "$(git rev-parse --git-path hooks)"
  (shopt -s nullglob && cd "$(git rev-parse --absolute-git-dir)" \
    && printf '%s\n' liza*)
}
git_files_before=$(git_files)

check "deactivate before any activation succeeds" bash "$liza_dir/deactivate.sh"
check "and leaves the local settings alone" \
  cmp -s .claude/settings.local.json "$pre_activation"

global_before=$(ls -la "$HOME/.claude/CLAUDE.md" 2>&1)
first_local="$clone/.git/first-settings.local.json"

check "first activation succeeds" liza init --claude --yes
cp .claude/settings.local.json "$first_local"
check "committed settings.json untouched" \
  git diff --quiet -- .claude/settings.json
check "git status clean" test -z "$(git status --porcelain)"
check "Liza hooks in settings.local.json" \
  jq -e '.hooks.SessionStart' .claude/settings.local.json
check "CLAUDE.local.md resolves to the contract" \
  test "$(readlink -f CLAUDE.local.md)" = "$(readlink -f "$HOME/.liza/CORE.md")"
check "global CLAUDE.md unchanged" \
  test "$(ls -la "$HOME/.claude/CLAUDE.md" 2>&1)" = "$global_before"
check "second activation succeeds" liza init --claude --yes
check "second activation is a no-op" \
  test "$(jq -S . .claude/settings.local.json)" = "$(jq -S . "$first_local")"
check "git status still clean" test -z "$(git status --porcelain)"

# Deactivation undoes activation and keeps an edit the user made since.
add_own_tool='.permissions.allow += ["Bash(my-own-tool:*)"]'
jq "$add_own_tool" .claude/settings.local.json >"$clone/.git/edited.json" \
  && cp "$clone/.git/edited.json" .claude/settings.local.json
jq "$add_own_tool" "$pre_activation" >"$clone/.git/expected.json"
check "deactivate succeeds" bash "$liza_dir/deactivate.sh"
check "local settings are the user's again, with the later edit" \
  test "$(jq -S . .claude/settings.local.json)" \
  = "$(jq -S . "$clone/.git/expected.json")"
check "contract unlinked" test ! -e CLAUDE.local.md -a ! -L CLAUDE.local.md
check "exclude file as before activation" \
  cmp -s "$exclude_file" "$clone/.git/pre-activation-exclude"
check "no activation files left" \
  test "$(git status --porcelain --ignored)" = "$files_before"
check "git hooks and git-dir files as before activation" \
  test "$(git_files)" = "$git_files_before"
cp .claude/settings.local.json "$clone/.git/deactivated.json"
check "second deactivate succeeds" bash "$liza_dir/deactivate.sh"
check "second deactivate changes nothing" \
  cmp -s .claude/settings.local.json "$clone/.git/deactivated.json"

# A file activation created and the user edited since is kept, and named.
check "activation before the edited-file check succeeds" \
  liza init --claude --yes
edited=$(jq -r '[.files[].path | select(contains("/.claude/hooks/"))][0]' \
  "$(git rev-parse --git-path liza)/activation.json")
echo "# mine" >>"$edited"
bash "$liza_dir/deactivate.sh" 2>"$clone/.git/kept.err"
check "deactivate keeps a created file the user edited" \
  grep -qx "# mine" "$edited"
check "deactivate names the kept file" \
  grep -q -F -- "$edited" "$clone/.git/kept.err"

# A user file at a path init writes to is overwritten by init, and restored by
# deactivate.
echo "user original" >"$edited"
check "activation over a user file succeeds" liza init --claude --yes
check "init overwrote the user file" test "$(cat "$edited")" != "user original"
check "deactivate succeeds after the overwrite" bash "$liza_dir/deactivate.sh"
check "deactivate restores the overwritten user file" \
  test "$(cat "$edited")" = "user original"

# If Liza's version was edited since, the edit stays and the original goes
# beside it.
check "activation over the user file again succeeds" liza init --claude --yes
echo "# edited" >>"$edited"
bash "$liza_dir/deactivate.sh" 2>"$clone/.git/pre-liza.err"
check "deactivate keeps an edited overwrite" grep -qx "# edited" "$edited"
check "and saves the user's original beside it" \
  test "$(cat "$edited.pre-liza")" = "user original"
check "and names where" \
  grep -q -F -- "$edited.pre-liza" "$clone/.git/pre-liza.err"
rm -f -- "$edited" "$edited.pre-liza"

check "re-activation succeeds" liza init --claude --yes

# A record that can't be read: activation says so, and deactivation falls back.
echo '{' >"$(git rev-parse --git-path liza)/activation.json"
liza init --claude --yes </dev/null >/dev/null 2>"$clone/.git/corrupt.err"
check "activation over a corrupt record warns" \
  grep -q "could not record" "$clone/.git/corrupt.err"
check "deactivate over a corrupt record succeeds" bash "$liza_dir/deactivate.sh"
check "and unlinks the contract" test ! -L CLAUDE.local.md
check "activation succeeds after a corrupt-record deactivate" \
  liza init --claude --yes
# The same with the record gone and the contract still linked.
rm -f "$(git rev-parse --git-path liza)/activation.json"
check "deactivate with no record succeeds" bash "$liza_dir/deactivate.sh"
check "and unlinks the contract" test ! -L CLAUDE.local.md
check "activation succeeds after a no-record deactivate" \
  liza init --claude --yes

# With ~/.claude/CLAUDE.md a file of the user's, Liza's init links the
# repo-root CLAUDE.md instead, which activation removes: the contract is linked
# at CLAUDE.local.md alone. The clone drops the project's own CLAUDE.md, which
# would leave init no place there.
own_home=$stub_home/own-home
mkdir -p "$own_home/.claude"
ln -s "$HOME/.liza" "$own_home/.liza"
echo mine >"$own_home/.claude/CLAUDE.md"
no_root=$stub_home/no-root
git clone -q "$repo" "$no_root"
git -C "$no_root" rm -q --ignore-unmatch CLAUDE.md
git -C "$no_root" -c user.name=t -c user.email=t@t -c commit.gpgsign=false \
  commit -q --allow-empty -m no-root
no_root_exclude=$no_root/.git/info/exclude
no_root_record=$no_root/.git/liza/activation.json
cp "$no_root_exclude" "$stub_home/no-root-exclude"
# shellcheck disable=SC2329 # run through check
own_home_init() {
  (cd "$no_root" && HOME="$own_home" liza init --claude --yes </dev/null \
    >/dev/null 2>&1)
}
check "activation with your own ~/.claude/CLAUDE.md succeeds" own_home_init
check "and links the contract at CLAUDE.local.md alone" \
  test "$(readlink "$no_root/CLAUDE.local.md")" = "$own_home/.liza/CORE.md" \
  -a ! -e "$no_root/CLAUDE.md" -a ! -L "$no_root/CLAUDE.md"
check "and adds no exclude line for CLAUDE.md" \
  bash -c "! grep -qxF /CLAUDE.md '$no_root_exclude'"
check "and leaves your ~/.claude/CLAUDE.md alone" \
  test "$(cat "$own_home/.claude/CLAUDE.md")" = mine
# An earlier version kept init's link at CLAUDE.md, excluded and recorded like
# the one at CLAUDE.local.md; activating again removes it.
ln -s "$own_home/.liza/CORE.md" "$no_root/CLAUDE.md"
echo /CLAUDE.md >>"$no_root_exclude"
jq --arg p "$no_root/CLAUDE.md" --arg l "$no_root/CLAUDE.local.md" \
  '.files += [.files[] | select(.path == $l) | .path = $p]
  | .exclude_lines += ["/CLAUDE.md"]' "$no_root_record" \
  >"$no_root_record.tmp" && mv "$no_root_record.tmp" "$no_root_record"
# shellcheck disable=SC2016 # a jq program
check "the earlier version's link is recorded" \
  jq -e --arg p "$no_root/CLAUDE.md" 'any(.files[]; .path == $p)' \
  "$no_root_record"
check "activating that clone again succeeds" own_home_init
check "and removes the CLAUDE.md link an earlier version kept" \
  test "$(readlink "$no_root/CLAUDE.local.md")" = "$own_home/.liza/CORE.md" \
  -a ! -e "$no_root/CLAUDE.md" -a ! -L "$no_root/CLAUDE.md"
check "and its exclude line" \
  bash -c "! grep -qxF /CLAUDE.md '$no_root_exclude'"
# shellcheck disable=SC2016 # a jq program
check "and drops both from the record" \
  jq -e --arg p "$no_root/CLAUDE.md" \
  'all(.files[]; .path != $p) and all(.exclude_lines[]; . != "/CLAUDE.md")' \
  "$no_root_record"
(cd "$no_root" && HOME="$own_home" bash "$liza_dir/deactivate.sh" 2>/dev/null)
check "then deactivate leaves the exclude file as before activation" \
  cmp -s "$no_root_exclude" "$stub_home/no-root-exclude"
check "and no contract link" \
  test ! -L "$no_root/CLAUDE.local.md" -a ! -L "$no_root/CLAUDE.md"
# A contract link at CLAUDE.md that no activation recorded is the user's.
ln -s "$own_home/.liza/CORE.md" "$no_root/CLAUDE.md"
check "activating with a CLAUDE.md link of yours succeeds" own_home_init
check "and keeps that link" \
  test "$(readlink "$no_root/CLAUDE.md")" = "$own_home/.liza/CORE.md"
# shellcheck disable=SC2016 # a jq program
check "and leaves it out of the record" \
  jq -e --arg p "$no_root/CLAUDE.md" 'all(.files[]; .path != $p)' \
  "$no_root_record"

# rtk's hook lands in an activated clone once, and not again on re-activation.
# The stubs stand in for liza (a no-op init keeps the real hooks above) and for
# rtk.
stub_liza </dev/null
mkdir -p "$stub_home/.liza/bin"
printf '#!/bin/sh\n' >"$stub_home/.liza/bin/rtk"
chmod +x "$stub_home/.liza/bin/rtk"
rtk_hooks() {
  jq --arg c "$stub_home/.liza/bin/rtk hook claude" \
    '[.hooks.PreToolUse[]?.hooks[]? | select(.command == $c)] | length' \
    .claude/settings.local.json
}
for run in first second; do
  stub_init "$clone" 2>/dev/null
  check "one rtk hook after the $run stubbed activation" test "$(rtk_hooks)" = 1
done

# Re-activations that change what Liza writes, in a fresh clone with a stub
# liza: the first adds an entry, sets a key and removes one, the second swaps
# the entry and sets the key again. Deactivation restores the original, neither
# the swapped-out entry nor the first value.
merge_clone=$(stub_clone merge-clone)
echo '{"permissions":{"allow":["mine"]},"model":"m0","statusLine":"s0"}' \
  >"$merge_clone/.claude/settings.local.json"
cp "$merge_clone/.claude/settings.local.json" "$merge_clone/.git/original.json"
stub_liza <<'EOF'
settings "$hook"
settings '.permissions.allow += ["liza-1"] | .model = "m1" | del(.statusLine)'
EOF
stub_init "$merge_clone" 2>/dev/null
stub_liza <<'EOF'
settings '.permissions.allow = (.permissions.allow - ["liza-1"] + ["liza-2"])
  | .model = "m2"'
EOF
stub_init "$merge_clone" 2>/dev/null
check "re-activations changed the settings" \
  jq -e '.model == "m2"' "$merge_clone/.claude/settings.local.json"
stub_deactivate "$merge_clone"
check "deactivate after changing re-activations restores the original" \
  test "$(jq -S . "$merge_clone/.claude/settings.local.json")" \
  = "$(jq -S . "$merge_clone/.git/original.json")"

# Liza's merge drops permissions.defaultMode; the clone's own stays, through
# re-activation and after deactivation.
mode_clone=$(stub_clone mode-clone)
echo '{"permissions":{"defaultMode":"acceptEdits"}}' \
  >"$mode_clone/.claude/settings.local.json"
stub_liza <<'EOF'
settings "$hook | del(.permissions.defaultMode)"
EOF
stub_init "$mode_clone" 2>"$stub_home/mode.err"
check "activation keeps the clone's permissions.defaultMode" \
  jq -e '.permissions.defaultMode == "acceptEdits"' \
  "$mode_clone/.claude/settings.local.json"
check "and says so" \
  grep -qF 'put permissions.defaultMode ("acceptEdits") back' \
  "$stub_home/mode.err"
stub_init "$mode_clone" 2>/dev/null
check "and so does re-activation" \
  jq -e '.permissions.defaultMode == "acceptEdits"' \
  "$mode_clone/.claude/settings.local.json"
# An init that skips the merge leaves the mode alone, and says nothing.
echo true | stub_liza
stub_init "$mode_clone" 2>"$stub_home/no-merge.err"
check "an init that skips the merge keeps the mode" \
  jq -e '.permissions.defaultMode == "acceptEdits"' \
  "$mode_clone/.claude/settings.local.json"
check "without saying it put it back" \
  test -z "$(grep -F defaultMode "$stub_home/no-merge.err")"
# shellcheck disable=SC2016 # expanded by the stub
echo 'settings "$hook | del(.permissions.defaultMode)"' | stub_liza
stub_deactivate "$mode_clone" 2>/dev/null
check "and so does deactivation" \
  test "$(jq -c . "$mode_clone/.claude/settings.local.json")" \
  = '{"permissions":{"defaultMode":"acceptEdits"}}'
no_mode_clone=$(stub_clone no-mode-clone)
stub_init "$no_mode_clone" 2>"$stub_home/no-mode.err"
check "activation adds no defaultMode the clone didn't have" \
  jq -e '.permissions // {} | has("defaultMode") | not' \
  "$no_mode_clone/.claude/settings.local.json"
check "and says nothing about one" \
  test -z "$(grep -F defaultMode "$stub_home/no-mode.err")"

# An init that removes a user's file or replaces their symlink, with a stub
# liza: deactivate restores both.
gone_clone=$(stub_clone gone-clone)
mkdir -p "$gone_clone/.claude/hooks" "$gone_clone/.claude/links"
echo "user file" >"$gone_clone/.claude/hooks/removed.sh"
ln -s /user/target "$gone_clone/.claude/links/linked.sh"
stub_liza <<'EOF'
rm -f .claude/hooks/removed.sh .claude/links/linked.sh
echo liza >.claude/links/linked.sh
echo liza >.claude/links/created.sh
ln -s "/liza target" .claude/links/created-link.sh
settings "$hook"
EOF
stub_init "$gone_clone" 2>/dev/null
check "the stub init removed the user's file" \
  test ! -e "$gone_clone/.claude/hooks/removed.sh"
# A deactivate that fails part-way (here: the links directory is read-only, so
# restoring the symlink and removing the created file fail while the other
# restore succeeds) keeps the record, originals and exclude lines, and a rerun
# finishes without taking the already-restored file for an edit. Root ignores
# the permissions this relies on.
if [ "$(id -u)" != 0 ]; then
  gone_record="$(git -C "$gone_clone" rev-parse --absolute-git-dir)/liza"
  chmod a-w "$gone_clone/.claude/links"
  stub_deactivate "$gone_clone" 2>/dev/null
  failed_rc=$?
  chmod u+w "$gone_clone/.claude/links"
  check "a deactivate that can't restore fails" test "$failed_rc" -ne 0
  check "and keeps the record and originals for a rerun" \
    test -f "$gone_record/activation.json" -a -d "$gone_record/originals"
  check "and keeps the leftover file hidden" \
    grep -qx /.claude/links/created.sh "$gone_clone/.git/info/exclude"
fi
stub_deactivate "$gone_clone" 2>"$stub_home/rerun.err"
rerun_rc=$?
check "deactivate (re)run succeeds" test "$rerun_rc" -eq 0
check "the rerun takes no restored file for an edit" \
  test ! -e "$gone_clone/.claude/hooks/removed.sh.pre-liza" \
  -a ! -s "$stub_home/rerun.err"
check "the rerun removes the created file and its exclude line" \
  bash -c "test ! -e '$gone_clone/.claude/links/created.sh' \
        && ! grep -qx /.claude/links/created.sh '$gone_clone/.git/info/exclude'"
check "and a created symlink whose target has a space" \
  test ! -L "$gone_clone/.claude/links/created-link.sh"
check "deactivate restores a user file init removed" \
  test "$(cat "$gone_clone/.claude/hooks/removed.sh")" = "user file"
check "deactivate restores a user symlink init replaced" \
  test "$(readlink "$gone_clone/.claude/links/linked.sh")" = /user/target

# A backup that can't be made (an unreadable user file) stops init before it
# runs. The stub liza succeeds on its own, so only the refusal can fail this
# activation.
if [ "$(id -u)" != 0 ]; then
  refuse_clone=$(stub_clone refuse-clone)
  mkdir -p "$refuse_clone/.claude/hooks"
  stub_liza <<'EOF'
settings "$hook"
EOF
  echo "user file" >"$refuse_clone/.claude/hooks/unreadable.sh"
  chmod 000 "$refuse_clone/.claude/hooks/unreadable.sh"
  stub_init "$refuse_clone" 2>"$stub_home/refuse.err"
  refuse_rc=$?
  chmod 600 "$refuse_clone/.claude/hooks/unreadable.sh"
  check "init refuses when a backup fails" test "$refuse_rc" -ne 0
  check "and says nothing was changed" \
    grep -q "could not back up" "$stub_home/refuse.err"
  check "and leaves the clone untouched" \
    test "$(cat "$refuse_clone/.claude/hooks/unreadable.sh")" = "user file" \
    -a ! -L "$refuse_clone/CLAUDE.local.md"
fi

# The next two scenarios' stub liza overwrites a user file, .claude/keep/f.sh.
stub_liza <<'EOF'
echo liza >.claude/keep/f.sh
settings "$hook"
EOF

# Saving a .pre-liza copy fails (read-only directory): the original isn't lost,
# and a rerun saves it.
if [ "$(id -u)" != 0 ]; then
  preliza_clone=$(stub_clone preliza-clone)
  mkdir -p "$preliza_clone/.claude/keep"
  echo "user file" >"$preliza_clone/.claude/keep/f.sh"
  stub_init "$preliza_clone" 2>/dev/null
  echo "# edited" >>"$preliza_clone/.claude/keep/f.sh"
  chmod a-w "$preliza_clone/.claude/keep"
  stub_deactivate "$preliza_clone" 2>/dev/null
  preliza_rc=$?
  chmod u+w "$preliza_clone/.claude/keep"
  check "a deactivate that can't save a .pre-liza copy fails" \
    test "$preliza_rc" -ne 0
  check "and keeps the original for a rerun" \
    test -d "$preliza_clone/.git/liza/originals"
  stub_deactivate "$preliza_clone" 2>/dev/null
  check "the rerun saves the .pre-liza copy" \
    test "$(cat "$preliza_clone/.claude/keep/f.sh.pre-liza" 2>/dev/null)" \
    = "user file"
fi

# An original saved before the record's write failed (a corrupt record here):
# deactivate puts it beside the file instead of dropping it with the rest of the
# record.
orphan_clone=$(stub_clone orphan-clone)
mkdir -p "$orphan_clone/.claude/keep" "$orphan_clone/.git/liza"
echo "user file" >"$orphan_clone/.claude/keep/f.sh"
echo '{' >"$orphan_clone/.git/liza/activation.json"
stub_init "$orphan_clone" 2>/dev/null
stub_deactivate "$orphan_clone" 2>"$stub_home/orphan-deactivate.err"
check "deactivate saves an unrecorded original beside its file" \
  test "$(cat "$orphan_clone/.claude/keep/f.sh.pre-liza" 2>/dev/null)" \
  = "user file"
check "and names it" \
  grep -q -F -- "f.sh.pre-liza" "$stub_home/orphan-deactivate.err"

# Files under Liza's own exclude lines: one its tools generate goes, edited or
# not; one the user had before activation stays, in .claude/ too, ignored or
# not, and so does one at a nested path the shim doesn't scan.
generated_clone=$(stub_clone generated-clone)
echo "user file" >"$generated_clone/insights.json"
mkdir -p "$generated_clone/sub" "$generated_clone/.claude/agents" \
  "$generated_clone/.claude/ignored"
echo "user file" >"$generated_clone/sub/x.log"
echo "user file" >"$generated_clone/.claude/agents/mine.md"
echo "user file" >"$generated_clone/.claude/ignored/mine.md"
echo /.claude/ignored/ >>"$generated_clone/.git/info/exclude"
stub_liza <<'EOF'
printf '%s\n' insights.json generated.log sub/x.log /.claude/agents/mine.md \
  /.claude/ignored/mine.md >>.git/info/exclude
settings "$hook"
EOF
stub_init "$generated_clone" 2>/dev/null
echo "# edited" >>"$generated_clone/insights.json"
echo liza >"$generated_clone/generated.log"
stub_deactivate "$generated_clone" 2>"$stub_home/generated.err"
generated_rc=$?
check "deactivate over generated files succeeds" test "$generated_rc" -eq 0
check "and removes a generated file" test ! -e "$generated_clone/generated.log"
check "and keeps one the user had before activation, with its edit" \
  grep -qx "# edited" "$generated_clone/insights.json"
check "and one in .claude/" \
  test "$(cat "$generated_clone/.claude/agents/mine.md")" = "user file"
check "and one in .claude/ the user ignores" \
  test "$(cat "$generated_clone/.claude/ignored/mine.md")" = "user file"
check "and keeps a nested one, named" \
  test "$(cat "$generated_clone/sub/x.log")" = "user file" \
  -a -n "$(grep -F sub/x.log "$stub_home/generated.err")"

# A re-activation that rewrites a file init had overwritten (a Liza pin bump):
# deactivate still restores the user's original in place.
reinit_clone=$(stub_clone reinit-clone)
mkdir -p "$reinit_clone/.claude/keep"
echo "user file" >"$reinit_clone/.claude/keep/f.sh"
for version in 1 2; do
  stub_liza <<EOF
echo liza-$version >.claude/keep/f.sh
settings "\$hook"
EOF
  stub_init "$reinit_clone" 2>/dev/null
done
check "re-activation rewrote the overwritten file" \
  test "$(cat "$reinit_clone/.claude/keep/f.sh")" = liza-2
check "deactivate after the rewrite succeeds" stub_deactivate "$reinit_clone"
check "and restores the user's original in place" \
  test "$(cat "$reinit_clone/.claude/keep/f.sh")" = "user file" \
  -a ! -e "$reinit_clone/.claude/keep/f.sh.pre-liza"

# Originals with no record and no contract link (an activation interrupted
# before either): deactivate still saves them beside their files, and drops
# one that matches its file.
interrupted_clone=$(stub_clone interrupted-clone)
mkdir -p "$interrupted_clone/.git/liza/originals/.claude/keep" \
  "$interrupted_clone/.claude/keep"
echo "user file" >"$interrupted_clone/.git/liza/originals/.claude/keep/f.sh"
echo liza >"$interrupted_clone/.claude/keep/f.sh"
for f in "$interrupted_clone"{,/.git/liza/originals}/.claude/keep/same.md; do
  echo "user notes" >"$f"
done
stub_deactivate "$interrupted_clone" 2>/dev/null
check "deactivate saves originals left without a record" \
  test "$(cat "$interrupted_clone/.claude/keep/f.sh.pre-liza" 2>/dev/null)" \
  = "user file"
check "and drops one matching its file" \
  test ! -e "$interrupted_clone/.claude/keep/same.md.pre-liza" \
  -a ! -e "$interrupted_clone/.git/liza/originals"

# Liza's init writes a linked worktree's activation into the main checkout, so
# only a main checkout activates; its deactivation removes the hook and exclude
# lines its worktrees share, and the files it created, odd names included.
stub_liza <<'EOF'
echo hook >"$(git rev-parse --git-path hooks)/liza-test-hook"
echo created >.claudeignore
echo created >'odd [1]*.txt'
settings "$hook"
EOF
main=$(stub_clone wt-main)
main_real=$(cd "$main" && pwd -P)
git -C "$main" worktree add -q "$main-linked" 2>/dev/null
echo '{}' >"$main-linked/.claude/settings.local.json"
# shellcheck disable=SC2329 # run through check
both_clean() {
  test -z "$(git -C "$main" status --porcelain)$(git -C "$main-linked" \
    status --porcelain)"
}
stub_init "$main-linked" 2>"$stub_home/wt.err"
linked_rc=$?
check "init refuses a linked worktree" \
  test "$linked_rc" -eq 75 -a ! -L "$main-linked/CLAUDE.local.md"
check "and names the main checkout" \
  grep -qF "main checkout, $main_real." "$stub_home/wt.err"
check "and changes neither checkout" \
  test ! -e "$main/.git/hooks/liza-test-hook" \
  -a ! -e "$main-linked/.claude/.liza-shim.lock"
check "whose git status stays clean" both_clean
# Container create skips it with a note; liza-activate records the refusal's
# own message.
recorded="$stub_home/.cache/enchantments/liza.failures"
in_linked() { # activation-steps-command
  (cd "$main-linked" && HOME="$stub_home" bash -c \
    '. "$1/activation-steps.sh" && top=$PWD && '"$1" _ "$liza_dir")
}
in_linked activatable 2>"$stub_home/skip.err"
skip_rc=$?
check "container create skips a linked worktree" test "$skip_rc" -ne 0
check "with a note naming the main checkout" \
  grep -qF "main checkout, $main_real, so $main-linked isn't activated" \
  "$stub_home/skip.err"
check "and records nothing" \
  bash -c "! grep -qsF '$main-linked' '$recorded'"
in_linked activate_clone 2>/dev/null
refused="Liza isn't activated in $main-linked: Liza activates only a repo's"
check "activation records the refusal" \
  grep -qF "$refused main checkout, $main_real." "$recorded"
check "and not as a failed init" \
  bash -c "! grep -q 'liza init failed' '$recorded'"
# So is a checkout whose git dir is elsewhere, as after --separate-git-dir.
sep="$stub_home/sep"
git clone -q --separate-git-dir="$stub_home/sep-git" "$repo" "$sep" \
  && echo '{}' >"$sep/.claude/settings.local.json"
stub_init "$sep" 2>"$stub_home/sep.err"
sep_rc=$?
check "init refuses a checkout whose git dir isn't its own .git" \
  test "$sep_rc" -eq 75 -a ! -L "$sep/CLAUDE.local.md" \
  -a ! -e "$sep/.claude/.liza-shim.lock"
check "and says so" grep -qF "git dir is its own .git." "$stub_home/sep.err"
stub_init "$main" 2>/dev/null
check "the main checkout activates" test -L "$main/CLAUDE.local.md"
check "an odd name gets one escaped exclude line" \
  grep -qxF '/odd \[1]\*.txt' "$main/.git/info/exclude"
check "git status is clean in both checkouts" both_clean
stub_deactivate "$main" 2>/dev/null
check "deactivating removes the shared hook" \
  test ! -e "$main/.git/hooks/liza-test-hook"
check "and the exclude lines" \
  bash -c "! grep -q -e claudeignore -e odd '$main/.git/info/exclude'"
check "and the files, odd names included" \
  test ! -e "$main/.claudeignore" -a ! -e "$main/odd [1]*.txt"

# Liza's init acts on the clone it runs in, whatever -C names, so the shim
# refuses a -C outside that clone, before or after the subcommand.
other=$(stub_clone c-other)
init_in_main() { # liza-arguments...
  (cd "$main" && HOME="$stub_home" bash "$shim" "$@" </dev/null >/dev/null \
    2>&1)
}
init_in_main -C "$other" init --claude --yes
before_rc=$?
init_in_main init --claude --yes --project-root="$other"
after_rc=$?
init_in_main init -C"$other" --claude --yes
joined_rc=$?
init_in_main init --claude --yes --project-root "$other"
spaced_rc=$?
check "init refuses -C naming another clone" \
  test "$before_rc" -eq 75 -a "$after_rc" -eq 75 -a "$joined_rc" -eq 75 \
  -a "$spaced_rc" -eq 75
check "and activates neither clone" \
  test ! -L "$main/CLAUDE.local.md" -a ! -L "$other/CLAUDE.local.md" \
  -a "$(cat "$other/.claude/settings.local.json")" = '{}'
check "and leaves the committed settings.json untouched" \
  git -C "$main" diff --quiet -- .claude/settings.json
init_in_main -C "$main/.claude" init --claude --yes
inside_rc=$?
check "init with -C inside the clone activates it" \
  test "$inside_rc" -eq 0 -a -L "$main/CLAUDE.local.md"
stub_deactivate "$main" 2>/dev/null
init_in_main --update-channel -C init --claude --yes
check "a -C that's --update-channel's value isn't read as -C" test $? -eq 0
stub_deactivate "$main" 2>/dev/null

# A symlink at .claude, .claude/skills or .claude/hooks refuses init before it
# runs, wherever it points. Here .claude/skills points outside the clone, at a
# folder holding the user's link named like a Liza skill.
mkdir -p "$stub_home/.liza/skills/stub-skill"
touch "$stub_home/.liza/skills/stub-skill/SKILL.md"
stub_liza <<'EOF'
mkdir -p .claude/hooks && echo liza >.claude/hooks/liza.sh
settings "$hook"
EOF
linked=$(stub_clone linked-dirs)
shared="$stub_home/shared"
mkdir "$shared"
ln -s user-skill "$shared/stub-skill"
ln -s "$shared" "$linked/.claude/skills"
LIZA_SHIM_REFUSAL=$stub_home/linked.refusal stub_init "$linked" 2>/dev/null
skills_rc=$?
check "init refuses a symlinked .claude/skills" test "$skills_rc" -eq 75
check "and names it" grep -qF "$linked/.claude/skills is a symlink" \
  "$stub_home/linked.refusal"
check "and leaves the user's link where it points" \
  test "$(readlink "$shared/stub-skill")" = user-skill \
  -a "$(ls -A "$shared")" = stub-skill
check "and changes nothing in the clone" \
  test ! -L "$linked/CLAUDE.local.md" -a ! -e "$linked/.claude/hooks" \
  -a ! -e "$linked/.claude/.liza-shim.lock"
rm -- "$linked/.claude/skills"
ln -s "$stub_home/missing" "$linked/.claude/skills"
LIZA_SHIM_REFUSAL=$stub_home/linked.refusal stub_init "$linked" 2>/dev/null
dangling_rc=$?
check "init refuses a dangling .claude/skills symlink" \
  test "$dangling_rc" -eq 75 -a ! -e "$stub_home/missing"
check "and names it" grep -qF "$linked/.claude/skills is a symlink" \
  "$stub_home/linked.refusal"
rm -- "$linked/.claude/skills"
ln -s "$shared" "$linked/.claude/hooks"
LIZA_SHIM_REFUSAL=$stub_home/linked.refusal stub_init "$linked" 2>/dev/null
hooks_rc=$?
check "init refuses a symlinked .claude/hooks" \
  test "$hooks_rc" -eq 75 -a ! -e "$shared/liza.sh"
check "and names it" grep -qF "$linked/.claude/hooks is a symlink" \
  "$stub_home/linked.refusal"
rm -- "$linked/.claude/hooks"
# A link into the clone too: git doesn't list files through it.
mv "$linked/.claude" "$linked/claude-dir"
ln -s claude-dir "$linked/.claude"
LIZA_SHIM_REFUSAL=$stub_home/linked.refusal stub_init "$linked" 2>/dev/null
claude_rc=$?
check "init refuses a .claude symlinked into the clone" \
  test "$claude_rc" -eq 75 -a ! -e "$linked/claude-dir/hooks" \
  -a ! -L "$linked/CLAUDE.local.md"
check "and names it" grep -qF "$linked/.claude is a symlink" \
  "$stub_home/linked.refusal"
# deactivate refuses the same way once .claude becomes a symlink after
# activation, here to a folder outside the clone holding what was moved.
moved=$(stub_clone moved-claude)
stub_init "$moved" 2>/dev/null
moved_out="$stub_home/moved-out"
mv "$moved/.claude" "$moved_out"
ln -s "$moved_out" "$moved/.claude"
cp -a "$moved_out" "$stub_home/moved-snapshot"
stub_deactivate "$moved" 2>"$stub_home/moved.err"
moved_rc=$?
check "deactivate refuses a symlinked .claude" test "$moved_rc" -eq 1
check "and names it" grep -qF "$moved/.claude is a symlink" \
  "$stub_home/moved.err"
check "and writes nothing where it points" \
  diff -r --no-dereference "$stub_home/moved-snapshot" "$moved_out"
rm -- "$moved/.claude"
mv "$moved_out" "$moved/.claude"
stub_deactivate "$moved" 2>/dev/null
check "and undoes activation once it's a directory again" \
  test ! -e "$moved/.claude/hooks/liza.sh" -a ! -L "$moved/CLAUDE.local.md" \
  -a ! -e "$moved/.git/liza/activation.json"
stub_init "$moved" 2>/dev/null
for sub in hooks skills; do
  mv "$moved/.claude/$sub" "$stub_home/moved-$sub"
  ln -s "$stub_home/moved-$sub" "$moved/.claude/$sub"
  stub_deactivate "$moved" 2>"$stub_home/moved.err"
  sub_rc=$?
  check "deactivate refuses a symlinked .claude/$sub" test "$sub_rc" -eq 1
  check "and names it" grep -qF "$moved/.claude/$sub is a symlink" \
    "$stub_home/moved.err"
  rm -- "$moved/.claude/$sub"
  mv "$stub_home/moved-$sub" "$moved/.claude/$sub"
done
# With nothing to undo, a symlinked .claude doesn't matter.
idle=$(stub_clone idle-claude)
mv "$idle/.claude" "$stub_home/idle-out"
ln -s "$stub_home/idle-out" "$idle/.claude"
check "deactivate in a clone that isn't activated ignores a symlinked .claude" \
  stub_deactivate "$idle"
# init refuses a symlink at a folder a provider flag has it write in, and
# only for that flag.
stub_liza <<'EOF'
settings "$hook"
printf '%s\n' "$INIT_PATHS" | while IFS= read -r rel; do
  [ -z "$rel" ] || { mkdir -p "$(dirname "$rel")" && echo liza >"$rel"; }
done
EOF
flagged=$(stub_clone linked-providers)
flagged_out="$stub_home/flagged-out"
mkdir "$flagged_out"
echo "user file" >"$flagged_out/liza.json"
while read -r dir rest; do
  read -ra flags <<<"$rest"
  mkdir -p "$flagged/$(dirname "$dir")"
  ln -s "$flagged_out" "$flagged/$dir"
  INIT_PATHS=$dir/liza.json LIZA_SHIM_REFUSAL=$stub_home/flagged.refusal \
    stub_init "$flagged" "${flags[@]}" 2>/dev/null
  flagged_rc=$?
  check "init ${flags[*]} refuses a symlinked $dir" test "$flagged_rc" -eq 75
  check "and names it" grep -qF "$flagged/$dir is a symlink" \
    "$stub_home/flagged.refusal"
  check "and leaves the user's file where it points" \
    test "$(cat "$flagged_out/liza.json")" = "user file" \
    -a "$(ls -A "$flagged_out")" = liza.json
  rm -r -- "${flagged:?}/${dir%%/*}"
done <<'EOF'
.codex/hooks --codex
.codex --cursor
.cursor --provider cursor-acp
.opencode/plugins --opencode
.opencode/tools --provider=opencode-acp
.copilot/hooks --copilot
.github/hooks --provider copilot
.github --copilot
.windsurf --provider devin
.windsurf/rules --provider=devin-acp
EOF
ln -s "$flagged_out" "$flagged/.github"
INIT_PATHS='' stub_init "$flagged" 2>/dev/null
check "init --claude alone ignores a symlinked .github" \
  test $? -eq 0 -a -L "$flagged/CLAUDE.local.md"
stub_deactivate "$flagged" 2>/dev/null
check "and so does deactivate when activation wrote nothing there" \
  test $? -eq 0 -a ! -L "$flagged/CLAUDE.local.md"
# Without each provider named once, as a plain flag or a known --provider id,
# init refuses a symlink at any provider's folder.
while read -ra args; do
  (cd "$flagged" && HOME="$stub_home" INIT_PATHS='' bash "$shim" "${args[@]}" \
    </dev/null >/dev/null 2>&1)
  check "${args[*]} refuses a symlinked .github" test $? -eq 75
done <<'EOF'
init
init --yes
-v init --auto-resume
init -C .
init --claude=false
init --codex=0
init --provider=
init --claude=false --codex
init --codex --codex
init --provider bogus
init goal
EOF
# A -C value spelled like a provider flag names no provider; a folder by that
# name in the clone gets it past the refusal of a -C outside the clone.
mkdir -- "$flagged/--claude"
for opt in -C --project-root; do
  rm -f -- "$stub_home/flagged.refusal"
  (cd "$flagged" && HOME="$stub_home" INIT_PATHS='' \
    LIZA_SHIM_REFUSAL=$stub_home/flagged.refusal bash "$shim" init "$opt" \
    --claude </dev/null >/dev/null 2>&1)
  flagged_rc=$?
  check "init $opt --claude refuses a symlinked .github" \
    test "$flagged_rc" -eq 75
  check "and names it" grep -qF "$flagged/.github is a symlink" \
    "$stub_home/flagged.refusal"
done
rmdir -- "$flagged/--claude"
(cd "$flagged" && HOME="$stub_home" INIT_PATHS='' \
  LIZA_SHIM_REFUSAL=$stub_home/flagged.refusal bash "$shim" init \
  </dev/null >/dev/null 2>&1)
check "and the refusal offers naming providers instead" \
  grep -qF "such as --claude" "$stub_home/flagged.refusal"
rm -- "$flagged/.github"
ln -s "$flagged_out" "$flagged/.codex"
INIT_PATHS='' stub_init "$flagged" --copilot 2>/dev/null
check "init --claude --copilot ignores a symlinked .codex" \
  test $? -eq 0 -a -L "$flagged/CLAUDE.local.md"
stub_deactivate "$flagged" 2>/dev/null
INIT_PATHS='' stub_init "$flagged" --copilot --copilot=false 2>/dev/null
check "but init --claude --copilot --copilot=false refuses it" test $? -eq 75
rm -- "$flagged/.codex"
# deactivate refuses a symlink at a folder holding a file the record lists.
INIT_PATHS=.codex/hooks/liza.sh stub_init "$flagged" --codex 2>/dev/null
mv "$flagged/.codex" "$stub_home/codex-out"
ln -s "$stub_home/codex-out" "$flagged/.codex"
stub_deactivate "$flagged" 2>"$stub_home/flagged.err"
codex_rc=$?
check "deactivate refuses a symlinked .codex that activation wrote in" \
  test "$codex_rc" -eq 1 -a -e "$stub_home/codex-out/hooks/liza.sh"
check "and names it" grep -qF "$flagged/.codex is a symlink" \
  "$stub_home/flagged.err"
rm -- "$flagged/.codex"
mv "$stub_home/codex-out" "$flagged/.codex"
stub_deactivate "$flagged" 2>/dev/null
check "and undoes activation once it's a directory again" \
  test ! -e "$flagged/.codex/hooks/liza.sh" -a ! -L "$flagged/CLAUDE.local.md"
# Likewise for a folder known only from a user file init overwrote.
mkdir -p "$flagged/.github/hooks"
echo "user file" >"$flagged/.github/hooks/liza.json"
INIT_PATHS=.github/hooks/liza.json stub_init "$flagged" --copilot 2>/dev/null
mv "$flagged/.github" "$stub_home/github-out"
ln -s "$stub_home/github-out" "$flagged/.github"
stub_deactivate "$flagged" 2>/dev/null
github_rc=$?
check "deactivate refuses a symlinked .github holding a file init overwrote" \
  test "$github_rc" -eq 1 -a "$(cat "$stub_home/github-out/hooks/liza.json")" \
  = liza
rm -- "$flagged/.github"
mv "$stub_home/github-out" "$flagged/.github"
stub_deactivate "$flagged" 2>/dev/null
check "and restores the file once it's a directory again" \
  test "$(cat "$flagged/.github/hooks/liza.json")" = "user file"
rm -r -- "$flagged/.github"
rm -r -- "$stub_home/.liza/skills"

# Activation keeps the exclude file's last line whole, and records a file it
# creates under a line that already hides it; a generated link goes too.
edge_clone=$(stub_clone edge-clone)
printf '/.claude/made.txt' >"$edge_clone/.git/info/exclude"
stub_liza <<'EOF'
echo made >.claude/made.txt
ln -s .claude made-link
settings "$hook"
EOF
stub_init "$edge_clone" 2>/dev/null
check "an exclude file without a final newline keeps its last line" \
  grep -qx /.claude/made.txt "$edge_clone/.git/info/exclude"
check "and gets the new lines on their own" \
  grep -qx /made-link "$edge_clone/.git/info/exclude"
stub_deactivate "$edge_clone" 2>/dev/null
check "deactivate removes a created file the exclude file hid" \
  test ! -e "$edge_clone/.claude/made.txt"
check "and a created link to a directory" test ! -L "$edge_clone/made-link"

# With CLAUDE.local.md the user's, the contract goes to .claude/CLAUDE.md. The
# stub places and excludes CLAUDE.local.md when it's free, as Liza's init does
# when no other place is, and fails when a file of the user's is there, as
# v0.10.0's does.
places_md=$(
  cat <<'EOF'
settings "$hook"
if [ ! -e CLAUDE.local.md ] && [ ! -L CLAUDE.local.md ]; then
  ln -s "$HOME/.liza/CORE.md" CLAUDE.local.md
  echo /CLAUDE.local.md >>"$(git rev-parse --git-path info/exclude)"
elif [ "$(readlink CLAUDE.local.md)" != "$HOME/.liza/CORE.md" ]; then
  exit 1
fi
EOF
)
stub_liza <<<"$places_md"
own_md=$(stub_clone own-md)
echo mine >"$own_md/CLAUDE.local.md"
# An exclude line of the user's that isn't valid UTF-8 stays, in a UTF-8
# locale, when the shim and deactivate rewrite the exclude file.
odd_line=$'/odd\xffname'
echo "$odd_line" >>"$own_md/.git/info/exclude"
own_status=$(git -C "$own_md" status --porcelain --ignored)
LC_ALL=C.UTF-8 stub_init "$own_md" 2>/dev/null
own_rc=$?
check "init with your own CLAUDE.local.md succeeds" test "$own_rc" -eq 0
check "and keeps it as it was" \
  test ! -L "$own_md/CLAUDE.local.md" \
  -a "$(cat "$own_md/CLAUDE.local.md")" = mine
check "and links the contract at .claude/CLAUDE.md" \
  test "$(readlink "$own_md/.claude/CLAUDE.md")" = \
  "$stub_home/.liza/CORE.md"
check "and drops the exclude line Liza added for CLAUDE.local.md" \
  bash -c "! grep -qxF /CLAUDE.local.md '$own_md/.git/info/exclude'"
check "and keeps your exclude line that isn't valid UTF-8" \
  env LC_ALL=C grep -qxF "$odd_line" "$own_md/.git/info/exclude"
check "and git status shows only what it showed before" \
  test "$(git -C "$own_md" status --porcelain)" \
  = "$(grep -v '^!!' <<<"$own_status")"
check "and leaves nothing held" \
  test ! -e "$own_md/.git/liza/CLAUDE.local.md.held"
LC_ALL=C.UTF-8 stub_deactivate "$own_md" 2>/dev/null
check "deactivate removes the .claude/CLAUDE.md link" \
  test ! -e "$own_md/.claude/CLAUDE.md" -a ! -L "$own_md/.claude/CLAUDE.md"
check "and keeps your CLAUDE.local.md" \
  test "$(cat "$own_md/CLAUDE.local.md")" = mine
check "and keeps your exclude line that isn't valid UTF-8" \
  env LC_ALL=C grep -qxF "$odd_line" "$own_md/.git/info/exclude"
check "and drops the exclude line activation added for .claude/CLAUDE.md" \
  bash -c "! grep -qxF /.claude/CLAUDE.md '$own_md/.git/info/exclude'"
# A failed init puts the file back over the link it placed.
printf '%s\nexit 1\n' "$places_md" | stub_liza
stub_init "$own_md" 2>/dev/null
check "a failed init puts your CLAUDE.local.md back" \
  test ! -L "$own_md/CLAUDE.local.md" \
  -a "$(cat "$own_md/CLAUDE.local.md")" = mine \
  -a ! -e "$own_md/.git/liza/CLAUDE.local.md.held"
check "and drops the exclude line it added" \
  bash -c "! grep -qxF /CLAUDE.local.md '$own_md/.git/info/exclude'"
# So does an interrupted one: the shim's trap runs once the stub exits.
# shellcheck disable=SC2016 # expanded by the stub
printf '%s\n%s\nkill -INT "$PPID"\n' "$places_md" \
  '[ -L CLAUDE.local.md ] && touch .git/int-placed' | stub_liza
stub_init "$own_md" 2>/dev/null
int_md_rc=$?
check "the stub placed its link before the interrupt" \
  test -e "$own_md/.git/int-placed"
check "an interrupted init exits 130 and puts your CLAUDE.local.md back" \
  test "$int_md_rc" -eq 130 -a ! -L "$own_md/CLAUDE.local.md" \
  -a "$(cat "$own_md/CLAUDE.local.md")" = mine \
  -a ! -e "$own_md/.git/liza/CLAUDE.local.md.held"
check "and drops the exclude line it added" \
  bash -c "! grep -qxF /CLAUDE.local.md '$own_md/.git/info/exclude'"
# A copy an interrupted init held refuses the next one.
mkdir -p "$own_md/.git/liza"
echo held >"$own_md/.git/liza/CLAUDE.local.md.held"
stub_init "$own_md" 2>/dev/null
held_md_rc=$?
check "init refuses while a held CLAUDE.local.md is left" \
  test "$held_md_rc" -eq 75 -a ! -L "$own_md/.claude/CLAUDE.md"
rm "$own_md/.git/liza/CLAUDE.local.md.held"
# With .claude/CLAUDE.md the user's too, init refuses, naming both.
echo also-mine >"$own_md/.claude/CLAUDE.md"
stub_init "$own_md" 2>"$stub_home/both-md.err"
both_md_rc=$?
check "init refuses when both contract places are your own files" \
  test "$both_md_rc" -eq 75 \
  -a "$(cat "$own_md/CLAUDE.local.md")" = mine \
  -a "$(cat "$own_md/.claude/CLAUDE.md")" = also-mine
check "and names both" \
  grep -qF "$own_md/CLAUDE.local.md and $own_md/.claude/CLAUDE.md" \
  "$stub_home/both-md.err"
# A committed .claude/CLAUDE.md leaves only CLAUDE.local.md to move.
git -C "$own_md" add -f .claude/CLAUDE.md
git -C "$own_md" -c user.name=t -c user.email=t@t -c commit.gpgsign=false \
  commit -qm contract
stub_init "$own_md" 2>"$stub_home/both-md.err"
check "and when .claude/CLAUDE.md is committed, says to move CLAUDE.local.md" \
  grep -qF "move $own_md/CLAUDE.local.md aside" "$stub_home/both-md.err"

# Activation's link at CLAUDE.local.md, replaced by a file of the user's,
# sends the contract to .claude/CLAUDE.md, and the exclude line the first
# activation added goes.
stub_liza <<<"$places_md"
moves_md=$(stub_clone moves-md)
stub_init "$moves_md" 2>/dev/null
check "init with CLAUDE.local.md free links the contract there" \
  test "$(readlink "$moves_md/CLAUDE.local.md")" = "$stub_home/.liza/CORE.md"
rm "$moves_md/CLAUDE.local.md"
echo mine >"$moves_md/CLAUDE.local.md"
stub_init "$moves_md" 2>/dev/null
check "replacing that link with your own file moves the contract" \
  test "$(cat "$moves_md/CLAUDE.local.md")" = mine \
  -a "$(readlink "$moves_md/.claude/CLAUDE.md")" = \
  "$stub_home/.liza/CORE.md"
check "and drops the exclude line the first activation added" \
  bash -c "! grep -qxF /CLAUDE.local.md '$moves_md/.git/info/exclude'"
# Once CLAUDE.local.md is free again, the contract goes back there.
rm "$moves_md/CLAUDE.local.md"
stub_init "$moves_md" 2>/dev/null
check "with CLAUDE.local.md free again, the contract is linked there" \
  test "$(readlink "$moves_md/CLAUDE.local.md")" = \
  "$stub_home/.liza/CORE.md" \
  -a ! -e "$moves_md/.claude/CLAUDE.md" -a ! -L "$moves_md/.claude/CLAUDE.md"
check "and drops the exclude line for .claude/CLAUDE.md" \
  bash -c "! grep -qxF /.claude/CLAUDE.md '$moves_md/.git/info/exclude'"
stub_deactivate "$moves_md" 2>/dev/null
check "and deactivate removes the link and both exclude lines" \
  bash -c "! { [ -e '$moves_md/CLAUDE.local.md' ] \
    || [ -L '$moves_md/CLAUDE.local.md' ] \
    || grep -qxF -e /CLAUDE.local.md -e /.claude/CLAUDE.md \
      '$moves_md/.git/info/exclude'; }"

# Once your file replaces activation's link at CLAUDE.local.md, an exclude
# line you then add for it is yours, and deactivate doesn't count the file as
# one activation left.
took_md=$(stub_clone took-md)
stub_init "$took_md" 2>/dev/null
rm "$took_md/CLAUDE.local.md"
echo mine >"$took_md/CLAUDE.local.md"
stub_init "$took_md" 2>/dev/null
echo /CLAUDE.local.md >>"$took_md/.git/info/exclude"
stub_init "$took_md" 2>/dev/null
check "an exclude line you add later for your CLAUDE.local.md stays" \
  grep -qxF /CLAUDE.local.md "$took_md/.git/info/exclude"
stub_deactivate "$took_md" 2>"$stub_home/took-md.err"
check "and deactivate keeps it" \
  grep -qxF /CLAUDE.local.md "$took_md/.git/info/exclude"
check "and doesn't name your CLAUDE.local.md as left for you to check" \
  test "$(cat "$took_md/CLAUDE.local.md")" = mine \
  -a -z "$(grep -F "$took_md/CLAUDE.local.md" "$stub_home/took-md.err")"

# A killed init leaves your CLAUDE.local.md held, and deactivate puts it back
# over init's link, with no copy beside it.
# shellcheck disable=SC2016 # expanded by the stub
printf '%s\nkill -KILL "$PPID"\n' "$places_md" | stub_liza
killed_md=$(stub_clone killed-md)
echo mine >"$killed_md/CLAUDE.local.md"
stub_init "$killed_md" 2>/dev/null
check "a killed init leaves your CLAUDE.local.md held" \
  test "$(cat "$killed_md/.git/liza/CLAUDE.local.md.held")" = mine
rmdir "$killed_md/.claude/.liza-shim.lock"
stub_deactivate "$killed_md" 2>/dev/null
check "and deactivate puts it back" \
  test ! -L "$killed_md/CLAUDE.local.md" \
  -a "$(cat "$killed_md/CLAUDE.local.md")" = mine \
  -a ! -e "$killed_md/.git/liza/CLAUDE.local.md.held" \
  -a ! -e "$killed_md/CLAUDE.local.md.pre-liza"
# A committed CLAUDE.local.md isn't backed up, so the held file is all an init
# killed before it links the contract leaves.
# shellcheck disable=SC2016 # expanded by the stub
printf 'kill -KILL "$PPID"\n' | stub_liza
committed_md=$(stub_clone committed-md)
echo mine >"$committed_md/CLAUDE.local.md"
git -C "$committed_md" add -f CLAUDE.local.md
git -C "$committed_md" -c user.name=t -c user.email=t@t \
  -c commit.gpgsign=false commit -qm local
stub_init "$committed_md" 2>/dev/null
rmdir "$committed_md/.claude/.liza-shim.lock"
stub_deactivate "$committed_md" 2>/dev/null
check "and puts back a committed one when that is all a killed init left" \
  test -z "$(git -C "$committed_md" status --porcelain -- CLAUDE.local.md)" \
  -a ! -e "$committed_md/.git/liza/CLAUDE.local.md.held"
stub_liza <<<"$places_md"

# A symlink of the user's at CLAUDE.local.md is theirs too, and so is an
# exclude line for it from before activation.
link_md=$(stub_clone link-md)
echo mine >"$stub_home/mine.md"
ln -s "$stub_home/mine.md" "$link_md/CLAUDE.local.md"
echo /CLAUDE.local.md >>"$link_md/.git/info/exclude"
stub_init "$link_md" 2>/dev/null
check "init keeps your symlink at CLAUDE.local.md" \
  test "$(readlink "$link_md/CLAUDE.local.md")" = "$stub_home/mine.md" \
  -a "$(readlink "$link_md/.claude/CLAUDE.md")" = \
  "$stub_home/.liza/CORE.md"
check "and your exclude line for it" \
  grep -qxF /CLAUDE.local.md "$link_md/.git/info/exclude"

# A .claude/CLAUDE.md of the user's, with CLAUDE.local.md free, is left alone.
own_claude_md=$(stub_clone own-claude-md)
echo mine >"$own_claude_md/.claude/CLAUDE.md"
stub_init "$own_claude_md" 2>/dev/null
check "init leaves your .claude/CLAUDE.md when CLAUDE.local.md is free" \
  test "$(cat "$own_claude_md/.claude/CLAUDE.md")" = mine \
  -a "$(readlink "$own_claude_md/CLAUDE.local.md")" = \
  "$stub_home/.liza/CORE.md"

# Neither Liza v0.9.1 nor v0.10.0 writes a file of its own at CLAUDE.local.md;
# if one did, your file would stay held, and so would the exclude line.
stub_liza <<'EOF'
settings "$hook"
echo liza >CLAUDE.local.md
echo /CLAUDE.local.md >>"$(git rev-parse --git-path info/exclude)"
EOF
wrote_md=$(stub_clone wrote-md)
echo mine >"$wrote_md/CLAUDE.local.md"
stub_init "$wrote_md" 2>"$stub_home/wrote-md.err"
check "an init that writes CLAUDE.local.md leaves yours held, and names it" \
  test "$(cat "$wrote_md/.git/liza/CLAUDE.local.md.held")" = mine \
  -a -n "$(grep -F "$wrote_md/.git/liza/CLAUDE.local.md.held" \
    "$stub_home/wrote-md.err")"
check "and keeps the exclude line" \
  grep -qxF /CLAUDE.local.md "$wrote_md/.git/info/exclude"

# The shim's own refusals and failures, each told apart by its exit code.
refusals_clone=$(stub_clone refusals-clone)
stub_liza <<'EOF'
settings "$hook"
EOF
mkdir "$refusals_clone/.claude/.liza-shim.lock"
stub_init "$refusals_clone" 2>/dev/null
clone_lock_rc=$?
check "init refuses while the clone's own lock is held" \
  test "$clone_lock_rc" -eq 75 -a -d "$refusals_clone/.claude/.liza-shim.lock"
rmdir "$refusals_clone/.claude/.liza-shim.lock"
echo 'exit 75' | stub_liza
stub_init "$refusals_clone" 2>/dev/null
init_75_rc=$?
check "an init exiting with the refusal code fails with 1" \
  test "$init_75_rc" -eq 1
if [ "$(id -u)" != 0 ]; then
  chmod a-w "$refusals_clone/.claude"
  stub_init "$refusals_clone" 2>"$stub_home/no-lock.err"
  no_lock_rc=$?
  chmod u+w "$refusals_clone/.claude"
  check "a lock that can't be created fails with 1" test "$no_lock_rc" -eq 1
  check "and says so" grep -q "can't create" "$stub_home/no-lock.err"
fi
# With an index gate on, a hook of the repo's own refuses init, named.
mkdir -p "$stub_home/.liza/toolchain"
echo "export LIZA_ENABLE_STACKLIT='1'" >"$stub_home/.liza/toolchain/env.sh"
printf '#!/bin/sh\necho mine\n' >"$refusals_clone/.git/hooks/post-commit"
stub_init "$refusals_clone" 2>"$stub_home/own-hook.err"
own_hook_rc=$?
rm -f "$stub_home/.liza/toolchain/env.sh" \
  "$refusals_clone/.git/hooks/post-commit"
check "init refuses a repo's own index hook" \
  test "$own_hook_rc" -eq 75 -a ! -L "$refusals_clone/CLAUDE.local.md"
check "and names it" \
  grep -q "own post-commit git hook" "$stub_home/own-hook.err"
# A dangling link at a hook's path counts as the repo's own: init fails on it.
echo "export LIZA_ENABLE_STACKLIT='1'" >"$stub_home/.liza/toolchain/env.sh"
ln -s /nonexistent "$refusals_clone/.git/hooks/post-commit"
stub_init "$refusals_clone" 2>"$stub_home/dangling.err"
dangling_rc=$?
rm -f "$stub_home/.liza/toolchain/env.sh" \
  "$refusals_clone/.git/hooks/post-commit"
check "a dangling hook link refuses init" \
  test "$dangling_rc" -eq 75 -a ! -L "$refusals_clone/CLAUDE.local.md"
check "and names it" \
  grep -q "own post-commit git hook" "$stub_home/dangling.err"
# A hook Liza manages, or any hook with the gates off, lets init go ahead.
stub_liza <<'EOF'
settings "$hook"
EOF
own_hooks=$(git -C "$refusals_clone" rev-parse --path-format=absolute \
  --git-path hooks)
printf '#!/bin/sh\n# PAIRING-INDEX-HOOK: managed\n' >"$own_hooks/post-commit"
echo "export LIZA_ENABLE_STACKLIT='1'" >"$stub_home/.liza/toolchain/env.sh"
stub_init "$refusals_clone" 2>/dev/null
check "a hook Liza manages lets init go ahead" \
  test -L "$refusals_clone/CLAUDE.local.md"
stub_deactivate "$refusals_clone" 2>/dev/null
rm -f "$stub_home/.liza/toolchain/env.sh"
printf '#!/bin/sh\necho mine\n' >"$own_hooks/post-commit"
stub_init "$refusals_clone" 2>/dev/null
check "with the gates off, a hook of the repo's own lets init go ahead" \
  test -L "$refusals_clone/CLAUDE.local.md" \
  -a "$(cat "$own_hooks/post-commit")" = "$(printf '#!/bin/sh\necho mine')"
stub_deactivate "$refusals_clone" 2>/dev/null
rm -f "$own_hooks/post-commit"
# --help writes nothing, so it goes straight to Liza.
stub_liza <<'EOF'
echo "$*" >.liza-help-call
EOF
(cd "$refusals_clone" && HOME="$stub_home" bash "$shim" init --help \
  </dev/null >/dev/null)
check "init --help goes straight to Liza" \
  test "$(cat "$refusals_clone/.liza-help-call")" = "init --help" \
  -a ! -L "$refusals_clone/CLAUDE.local.md"
rm -f "$refusals_clone/.liza-help-call"

# Liza v0.10.0's Python SCIP autodiscovery gives an ancestor root a plan that
# covers nested roots too; scip-search v0.3.0's aggregate-index rejects the
# duplicate documents. The shim replaces overlapping roots with one plain
# override, and leaves other inits and plans alone.
stub_liza <<'EOF'
echo "$*" >"$HOME/init-args"
settings "$hook"
EOF
python_fixture() { # name [nested]
  local dir=$stub_home/$1
  git init -q -b main "$dir" || return 1
  git -C "$dir" config user.name t
  git -C "$dir" config user.email t@t
  mkdir -p "$dir/.claude" "$dir/src" "$dir/ci"
  echo '{}' >"$dir/.claude/settings.json"
  printf '[project]\nname = "fixture"\nversion = "0.1.0"\n' \
    >"$dir/pyproject.toml"
  printf 'def f():\n    return 1\n' >"$dir/src/lib.py"
  printf 'def test_f():\n    assert True\n' >"$dir/conftest.py"
  if [ "${2-}" = nested ]; then
    printf 'requests\n' >"$dir/ci/requirements.txt"
    printf 'def g():\n    return 2\n' >"$dir/ci/changes.py"
  fi
  git -C "$dir" add .
  git -C "$dir" -c commit.gpgsign=false commit -qm fixture
  echo "$dir"
}
python_init() { # dir more-init-args...
  (cd "$1" && HOME="$stub_home" LIZA_ENABLE_SCIP_SEARCH=1 \
    bash "$shim" init --claude --yes "${@:2}" </dev/null >/dev/null 2>&1)
}
nested_py=$(python_fixture nested-python nested)
python_init "$nested_py"
nested_rc=$?
check "a nested Python project's pairing init succeeds" \
  test "$nested_rc" -eq 0
check "and gets one Python plan for the outer root" \
  test "$(cat "$stub_home/init-args")" \
  = "init --claude --yes --scip-search-plan python=$nested_py"

override_py=$(python_fixture nested-python-override nested)
python_init "$override_py" --scip-search-plan "python=$override_py/ci"
check "a Python plan the caller gives is kept alone" \
  test "$(cat "$stub_home/init-args")" = \
  "init --claude --yes --scip-search-plan python=$override_py/ci"

plain_py=$(python_fixture plain-python)
python_init "$plain_py"
check "a Python project without nested roots keeps Liza's plan" \
  test "$(cat "$stub_home/init-args")" = "init --claude --yes"

go_py=$(python_fixture go-only-python nested)
python_init "$go_py" --scip-search go
check "an explicit language list without python gets no Python plan" \
  test "$(cat "$stub_home/init-args")" = "init --claude --yes --scip-search go"

full_py=$(python_fixture full-python nested)
(cd "$full_py" && HOME="$stub_home" LIZA_ENABLE_SCIP_SEARCH=1 \
  bash "$shim" init goal --claude --yes </dev/null >/dev/null 2>&1)
full_rc=$?
check "a full workspace init gets no pairing Python plan" \
  test "$full_rc" -eq 0 \
  -a "$(cat "$stub_home/init-args")" = "init goal --claude --yes"

# Init finds the Feature's pre-commit when PATH has none, as in a login shell
# whose /etc/profile reset PATH, and yours when PATH has one.
path_clone=$(stub_clone path-clone)
no_pre_commit=$(tr : '\n' <<<"$PATH" \
  | while IFS= read -r dir; do [ -x "$dir/pre-commit" ] || echo "$dir"; done \
  | paste -sd:)
for dir in "$stub_home/.liza/lib/pre-commit/bin" "$stub_home/mine-bin"; do
  mkdir -p "$dir"
  printf '#!/bin/sh\n' >"$dir/pre-commit"
  chmod +x "$dir/pre-commit"
done
stub_liza <<'EOF'
command -v pre-commit >"$HOME/pre-commit.found"
exit 1
EOF
PATH=$no_pre_commit stub_init "$path_clone" 2>/dev/null
check "init finds the Feature's pre-commit when PATH has none" \
  test "$(cat "$stub_home/pre-commit.found")" \
  = "$stub_home/.liza/lib/pre-commit/bin/pre-commit"
PATH=$stub_home/mine-bin:$no_pre_commit stub_init "$path_clone" 2>/dev/null
check "and yours when PATH has one" \
  test "$(cat "$stub_home/pre-commit.found")" \
  = "$stub_home/mine-bin/pre-commit"
rm -rf "$stub_home/.liza/lib" "$stub_home/mine-bin" \
  "$stub_home/pre-commit.found"

# In a repo that doesn't ignore them, local settings activation created and
# the user then edited stay after deactivation, and are named.
shown_clone=$(stub_clone shown-clone)
rm -f "$shown_clone/.claude/settings.local.json"
: >"$shown_clone/.gitignore"
git -C "$shown_clone" -c user.name=t -c user.email=t@t commit -qam unignore
stub_liza <<'EOF'
settings "$hook"
EOF
stub_init "$shown_clone" 2>/dev/null
jq '.permissions.allow += ["Bash(mine:*)"]' \
  "$shown_clone/.claude/settings.local.json" >"$stub_home/edited.json" \
  && mv "$stub_home/edited.json" "$shown_clone/.claude/settings.local.json"
stub_deactivate "$shown_clone" 2>"$stub_home/shown.err"
check "edited local settings in an unignoring repo are kept" \
  jq -e '.permissions.allow == ["Bash(mine:*)"]' \
  "$shown_clone/.claude/settings.local.json"
check "and named, once" \
  test "$(grep -o 'settings.local.json' "$stub_home/shown.err" | wc -l)" -eq 1

# Deactivation keeps local settings that held {} before activation, and removes
# ones activation created, even after a re-activation in a repo that ignores
# them.
empty_clone=$(stub_clone empty-clone)
stub_init "$empty_clone" 2>/dev/null
stub_deactivate "$empty_clone" 2>/dev/null
check "deactivate keeps local settings that held {} before activation" \
  test "$(jq -c . "$empty_clone/.claude/settings.local.json")" = '{}'
rm -f "$empty_clone/.claude/settings.local.json"
stub_init "$empty_clone" 2>/dev/null
stub_init "$empty_clone" 2>/dev/null
jq -e '.hooks.SessionStart | length > 0' \
  "$empty_clone/.claude/settings.local.json" >/dev/null 2>&1
created_hooks=$?
stub_deactivate "$empty_clone" 2>/dev/null
check "and removes ones activation created, after a re-activation too" \
  test "$created_hooks" -eq 0 \
  -a ! -e "$empty_clone/.claude/settings.local.json"
# A record from before the root created op still removes them, from the files
# list, in a repo that shows them.
rm -f "$shown_clone/.claude/settings.local.json"
stub_init "$shown_clone" 2>/dev/null
old_record="$shown_clone/.git/liza/activation.json"
jq '.settings -= [{op: "created", path: []}]' "$old_record" \
  >"$stub_home/old-record.json" \
  && mv "$stub_home/old-record.json" "$old_record"
jq -e 'any(.files[]; .path | endswith("/.claude/settings.local.json"))
  and all(.settings[]; .path != [])' "$old_record" >/dev/null 2>&1
listed=$?
stub_deactivate "$shown_clone" 2>/dev/null
check "and ones an older record lists" \
  test "$listed" -eq 0 -a ! -e "$shown_clone/.claude/settings.local.json"

# liza-activate without Liza installed says so.
missing_dir="$stub_home/missing-liza"
cp -R "$liza_dir" "$missing_dir"
printf '%s\n' 'liza_bin=/nonexistent/liza' 'liza_volume_ready() { :; }' \
  >>"$missing_dir/activation-steps.sh"
HOME="$stub_home" bash "$missing_dir/activate.sh" 2>"$stub_home/missing.err"
missing_rc=$?
check "liza-activate without Liza installed fails" test "$missing_rc" -ne 0
check "and says so" grep -q "isn't installed" "$stub_home/missing.err"

# --tools undoes the toolchain's registration, and only with --tools. The home
# is laid out as claude-code leaves it: a stub claude logs its calls, and
# ~/.claude.json links to a stub claude.json, which a copy of the staged
# scripts treats as claude-data's.
tools_home="$stub_home/tools"
tools_dir="$stub_home/tools-liza"
mkdir -p "$tools_home/.local/bin" "$tools_home/.claude"
cat >"$tools_home/.local/bin/claude" <<EOF
#!/bin/sh
echo "\$*" >>"$tools_home/claude-calls"
[ -z "\${CLAUDE_STUB_FAIL:-}" ]
EOF
chmod +x "$tools_home/.local/bin/claude"
ln -s "$tools_home/.claude/claude.json" "$tools_home/.claude.json"
cp -R "$liza_dir" "$tools_dir"
echo "claude_json=$tools_home/.claude/claude.json" \
  >>"$tools_dir/claude_ready.sh"
tools() { HOME="$tools_home" bash "$tools_dir/deactivate.sh" --tools; }
jq -n --arg p "$clone" --arg h "$tools_home" \
  '{projects: {($p): {
    mcpServers: {context7: {command: ($h + "/.liza/bin/context7-mcp")}},
    disabledMcpServers: ["one", "another"]}}}' \
  >"$tools_home/.claude/claude.json"
cp "$tools_home/.claude/claude.json" "$clone/.git/before-tools-claude.json"
cp .claude/settings.local.json "$clone/.git/before-tools.json"
tools
check "--tools removes context7" \
  grep -qx "mcp remove --scope local context7" "$tools_home/claude-calls"
check "--tools leaves disabledMcpServers alone" \
  test "$(jq -c --arg p "$clone" '.projects[$p].disabledMcpServers' \
    "$tools_home/.claude/claude.json")" = '["one","another"]'
check "--tools leaves the settings alone" \
  cmp -s .claude/settings.local.json "$clone/.git/before-tools.json"
rm -f "$tools_home/claude-calls"
jq -n --arg p "$clone" \
  '{projects: {($p): {mcpServers: {context7: {command: "true"}}}}}' \
  >"$tools_home/.claude/claude.json"
tools
check "--tools leaves a context7 it didn't register alone" \
  test ! -e "$tools_home/claude-calls"
jq -n '{mcpServers: {context7: {}}}' >"$tools_home/.claude/claude.json"
tools
check "--tools leaves a user-scope context7 alone" \
  test ! -e "$tools_home/claude-calls"
cp "$clone/.git/before-tools-claude.json" "$tools_home/.claude/claude.json"
CLAUDE_STUB_FAIL=1 tools 2>/dev/null
tools_failed_rc=$?
check "--tools fails when a removal fails" test "$tools_failed_rc" -ne 0
rm -f "$tools_home/claude-calls"
# Without claude-code, activation registered nothing, so --tools has nothing
# to remove and records nothing.
no_claude_dir="$stub_home/tools-liza-no-claude-code"
cp -R "$tools_dir" "$no_claude_dir"
claude_marker=/usr/local/share/enchantments/claude-code
sed -i "s|$claude_marker|$stub_home/no-claude-code|" \
  "$no_claude_dir/activation-steps.sh" "$no_claude_dir/claude_ready.sh"
rm -f "$tools_home/.cache/enchantments/liza.failures"
HOME="$tools_home" bash "$no_claude_dir/deactivate.sh" --tools
no_claude_rc=$?
check "--tools without claude-code succeeds" test "$no_claude_rc" -eq 0
check "and leaves claude alone" test ! -e "$tools_home/claude-calls"
check "and records nothing" \
  test ! -e "$tools_home/.cache/enchantments/liza.failures"
rm -f "$tools_home/claude-calls"

mkdir .claude/.liza-shim.lock
bash "$liza_dir/deactivate.sh" 2>/dev/null
lock_rc=$?
rmdir .claude/.liza-shim.lock
check "deactivate refuses while an init holds the lock" test "$lock_rc" -eq 1

PATH="$tools_home/.local/bin:$PATH" bash "$liza_dir/deactivate.sh"
plain_rc=$?
check "plain deactivate succeeds and leaves the toolchain alone" \
  test "$plain_rc" -eq 0 -a ! -e "$tools_home/claude-calls"

# A workspace another uid owns, as a root-owned mount: root's files are taken
# with sudo and activation goes on. A foreign non-root uid's workspace stays
# refused, with the same wording, before activation writes anything.
find_in() { # clone -> "ok <top>" or fail
  (cd "$1" && HOME="$stub_home" bash -c \
    '. "$1/activation-steps.sh" 2>/dev/null
     if find_clone; then echo "ok $top"; else echo fail; fi' _ "$liza_dir")
}
rooted_ws=$(stub_clone rooted-workspace)
sudo -n chown -R 0:0 "$rooted_ws"
check "the test workspace is root's" \
  test -n "$(find "$rooted_ws" -user 0 -print -quit)"
check "a root-owned workspace is claimed and activated" \
  test "$(find_in "$rooted_ws")" = "ok $rooted_ws"
check "and every file is the user's now" \
  test -z "$(find "$rooted_ws" ! -user "$(id -u)" -print -quit)"
foreign_ws=$(stub_clone foreign-workspace)
sudo -n chown -R 4242:4242 "$foreign_ws"
rm -f "$stub_home/.cache/enchantments/liza.failures"
check "a foreign-uid workspace is refused" \
  test "$(find_in "$foreign_ws")" = fail
refusal="the workspace $foreign_ws is owned by uid 4242, not you"
refusal+=" (uid $(id -u)), so Liza can't write its activation files there;"
refusal+=" recreate the container with a workspace your user owns, or chown"
refusal+=" it and run liza-activate"
check "naming it, its uid and both fixes" \
  grep -qF "$refusal" "$stub_home/.cache/enchantments/liza.failures"
check "and it is left alone, with no activation file written" \
  test -z "$(find "$foreign_ws" ! -user 4242 -print -quit)" \
  -a "$(cat "$foreign_ws/.claude/settings.local.json")" = '{}' \
  -a ! -e "$foreign_ws/CLAUDE.local.md"
sudo -n rm -rf "$rooted_ws" "$foreign_ws"

exit $((failures > 0))
