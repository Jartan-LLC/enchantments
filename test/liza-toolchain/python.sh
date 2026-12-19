#!/bin/bash
# shellcheck source-path=SCRIPTDIR
set -e
# shellcheck source=/dev/null # the CLI adds it at test time
source dev-container-features-test-lib
# shellcheck source=semble_answers.sh
. "$(dirname "$0")/semble_answers.sh"

# This image has a system Python 3.12 on PATH; semble's venv must still use
# the interpreter uv downloaded into the volume.
in_volume() {
  local python
  python=$(readlink -f ~/.liza/lib/semble/bin/python)
  [[ "$python" == /mnt/enchantments/liza/lib/python/* ]]
}
check "semble's interpreter is in the volume" in_volume
check "semble answers from the local model" semble_answers python
check "no failures recorded" \
  test -z "$(ls "$HOME"/.cache/enchantments/*.failures* 2>/dev/null)"

reportResults
