#!/bin/bash
# Runs in the nested-python scenario, a repo with a root Python project and a
# nested ci/ Python project: activation must emit one Python SCIP root, and a
# checkout through the installed hook must succeed.
set -e
# shellcheck source=/dev/null # the CLI adds it at test time
source dev-container-features-test-lib

# The CLI copies the test files into the workspace after create.
printf '%s\n' '/*.sh' /scenarios.json /dev-container-features-test-lib \
  >>.git/info/exclude

activated() {
  [ "$(readlink -f CLAUDE.local.md)" = "$(readlink -f ~/.liza/CORE.md)" ] \
    && test -f "$(git rev-parse --git-path liza)/activation.json"
}
python_cwds() {
  sed -n 's/.*scip-python index --cwd \([^ ]*\) --output .*/\1/p' \
    .git/hooks/liza-index.sh
}
python_roots() {
  sed -n 's/.*--root \([^ ]*\) --index .*python-[0-9][0-9]*\.scip.*/\1/p' \
    .git/hooks/liza-index.sh
}
one_python_root() {
  [ "$(python_cwds)" = "$PWD" ] && [ "$(python_roots)" = . ]
}
checkout_succeeds() {
  git checkout -q -b nested-python-probe >/dev/null 2>&1
}

check "Liza is activated for the clone" activated
check "the index hook is installed" \
  test -x .git/hooks/liza-index.sh \
  -a -L .git/hooks/post-checkout \
  -a "$(readlink .git/hooks/post-checkout)" = liza-index-hook.sh
check "the Python plan has one root, the repo root" one_python_root
check "a checkout through the hook succeeds" checkout_succeeds
check "no failures recorded" \
  test -z "$(ls "$HOME"/.cache/enchantments/*.failures* 2>/dev/null)"

reportResults
