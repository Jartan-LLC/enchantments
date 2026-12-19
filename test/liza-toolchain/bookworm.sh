#!/bin/bash
# shellcheck source-path=SCRIPTDIR
set -e
# shellcheck source=/dev/null # the CLI adds it at test time
source dev-container-features-test-lib
# shellcheck source=semble_answers.sh
. "$(dirname "$0")/semble_answers.sh"

# The CLI copies the test files into the workspace after create.
printf '%s\n' '/*.sh' /scenarios.json /dev-container-features-test-lib \
  >>.git/info/exclude

bin=/mnt/enchantments/liza/bin
reports=~/.cache/enchantments
on_path() { # tool
  [ "$(command -v "$1")" = "$bin/$1" ] && "$1" --version >/dev/null
}
hook() { # command-substring
  jq -e --arg c "$1" \
    'any(.hooks[]?[]?.hooks[]?; .command | contains($c))' \
    .claude/settings.local.json
}
no_hook() { # command-substring
  [ -f .claude/settings.local.json ] && ! hook "$1"
}
for tool in ast-grep yq stacklit scip-search functional-clusters mdtoc \
  bash-policy scip-python scip-typescript semble rg; do
  check "$tool runs from PATH" on_path "$tool"
done
check "context7's wrapper runs the private Node" \
  grep -q /mnt/enchantments/liza/lib/node/bin/node "$bin/context7-mcp"
check "semble answers from the local model" semble_answers fixture
check "no Node, Go or uv lands on PATH" \
  bash -c '! command -v node && ! command -v go && ! command -v uv'
check "bash-policy's hook is in the local settings" hook bash-policy
# The onCreateCommand registered context7 before activation, which keeps it.
# shellcheck disable=SC2016 # a jq program
check "a context7 registered before activation is kept" \
  jq -e --arg p "$PWD" '.projects[$p].mcpServers.context7.command == "true"' \
  ~/.claude.json
check "git status is clean" test -z "$(git status --porcelain)"

# rtk's only arm64 build needs glibc 2.39; bookworm has 2.36.
if [ "$(uname -m)" = aarch64 ]; then
  check "rtk is absent" test ! -e "$bin/rtk"
  check "the report names glibc" \
    grep -q 'glibc 2.39' "$reports/liza-toolchain.failures.reported"
  check "AGENT_TOOLS.md leaves rtk out, and only rtk" \
    bash -c "grep -q '^## Trusted Support Tools' ~/.liza/AGENT_TOOLS.md \
      && ! grep -qi rtk ~/.liza/AGENT_TOOLS.md"
  check "no rtk hook" no_hook "bin/rtk hook"
  check "nothing else recorded" \
    test "$(cd "$reports" && ls)" = liza-toolchain.failures.reported
else
  check "rtk runs from PATH" on_path rtk
  check "mdq runs from PATH" on_path mdq
  check "rtk's hook is in the local settings" hook "bin/rtk hook"
  check "AGENT_TOOLS.md describes rtk" \
    grep -q '^#### RTK' ~/.liza/AGENT_TOOLS.md
  check "no failures recorded" \
    test -z "$(ls "$HOME"/.cache/enchantments/*.failures* 2>/dev/null)"
fi

# tools.sh lists every pin onCreate records, so postStart checks each one.
known_pins() {
  local pin
  # shellcheck source=../../src/liza-toolchain/tools.sh
  . /usr/local/share/enchantments/liza-toolchain/tools.sh
  for pin in /mnt/enchantments/liza/bin/.pins/*; do
    [ -n "$(tool_files "${pin##*/}")" ] || return 1
  done
}
check "tools.sh knows every pin onCreate records" known_pins
# A semble model directory gone from the volume counts as semble missing.
model_gone() {
  (
    # shellcheck source=../../src/liza-toolchain/tools.sh
    . /usr/local/share/enchantments/liza-toolchain/tools.sh
    mount=$(mktemp -d) && trap 'rm -rf "$mount"' EXIT
    mkdir -p "$mount/bin" "$mount/lib/semble-model"
    ln -s /bin/true "$mount/bin/semble"
    [ "$(missing_files semble)" = "$mount/lib/semble-sparse-model" ]
  )
}
check "a gone semble model counts as semble missing" model_gone
# A pin tools.sh doesn't list, as a tool a later release dropped leaves one, is
# left alone at start.
echo old >/mnt/enchantments/liza/bin/.pins/dropped-tool
bash /usr/local/share/enchantments/liza-toolchain/postStart.sh 2>/dev/null
check "a dropped tool's pin isn't reported" \
  bash -c "! grep -qs dropped-tool $reports/liza-toolchain.failures.reported"
rm /mnt/enchantments/liza/bin/.pins/dropped-tool

# A stale pin is reinstalled on the next create. semble's models replace their
# directories whole, so a file an older pin left behind goes.
pins=/mnt/enchantments/liza/bin/.pins
models=/mnt/enchantments/liza/lib
echo stale >"$pins/yq"
echo stale >"$pins/semble"
touch "$models/semble-model/modules.json"
bash /usr/local/share/enchantments/liza-toolchain/onCreate.sh >/dev/null 2>&1
check "a stale pin is reinstalled" \
  bash -c "! grep -qx stale $pins/yq && yq --version"
# Succeeds when each model directory holds only its pinned files, with no
# <dir>.new beside it.
models_whole() {
  local dir
  for dir in semble-model semble-sparse-model; do
    [ "$(cd "$models/$dir" && echo *)" = \
      "config.json model.safetensors tokenizer.json" ] || return 1
    [ ! -e "$models/$dir.new" ] || return 1
  done
}
semble_reinstalled() {
  ! grep -qx stale "$pins/semble" && models_whole && semble_answers fixture
}
check "a stale semble pin refetches both models, and only their files" \
  semble_reinstalled

# A refetch that fails, here through a curl that always fails, keeps the models
# already there. The pin goes back afterwards, so the create below doesn't
# reinstall semble.
semble_pin=$(cat "$pins/semble")
echo stale >"$pins/semble"
stubs=$(mktemp -d)
printf '#!/bin/sh\nexit 22\n' >"$stubs/curl"
chmod +x "$stubs/curl"
PATH="$stubs:$PATH" \
  bash /usr/local/share/enchantments/liza-toolchain/onCreate.sh >/dev/null 2>&1
check "a failed semble refetch keeps both models whole" models_whole
check "a failed semble refetch is recorded" \
  grep -q '^semble install failed' "$reports/liza-toolchain.failures"
echo "$semble_pin" >"$pins/semble"
rm -r "$stubs"

# Tools gone from the volume are reported at start, unless failures are
# pending, and installed again on the next create. A first start reports what
# the creates above recorded (the failed semble refetch, and rtk on arm64),
# which would otherwise be pending and keep the check quiet.
hooks=/usr/local/share/enchantments/liza-toolchain
bash "$hooks/postStart.sh" 2>/dev/null
rm "$bin/yq" "$bin/scip-typescript" /mnt/enchantments/liza/lib/uv/uv
mkdir -p "$reports"
echo earlier >"$reports/liza-toolchain.failures"
bash "$hooks/postStart.sh" 2>/dev/null
check "a pending failure keeps the tool check quiet" \
  test "$(cat "$reports/liza-toolchain.failures.reported")" = earlier
bash "$hooks/postStart.sh" 2>/dev/null
check "tools gone from the volume are reported at start" \
  grep -q "not executable: scip-typescript uv yq" \
  "$reports/liza-toolchain.failures.reported"
bash "$hooks/onCreate.sh" >/dev/null 2>&1
check "the next create installs them again" \
  bash -c "yq --version && scip-typescript --version \
    && test -x /mnt/enchantments/liza/lib/uv/uv"

# shellcheck source=../../src/liza-toolchain/fetch_verified.sh
. /usr/local/share/enchantments/liza-toolchain/fetch_verified.sh
# shellcheck source=../../src/liza-toolchain/install_asset.sh
. /usr/local/share/enchantments/liza-toolchain/install_asset.sh
payload=$(mktemp) && echo payload >"$payload"
dest=$(mktemp -u)
refuses_wrong_digest() {
  ! install_asset "file://$payload" "$(printf '0%.0s' {1..64})" "" "$dest" \
    && [ ! -e "$dest" ]
}
installs_right_digest() {
  install_asset "file://$payload" "$(sha256sum "$payload" | cut -c1-64)" "" \
    "$dest" && [ -x "$dest" ] && cmp -s "$payload" "$dest"
}
check "install_asset refuses a wrong digest and installs nothing" \
  refuses_wrong_digest
check "install_asset installs on the right digest" installs_right_digest

reportResults
