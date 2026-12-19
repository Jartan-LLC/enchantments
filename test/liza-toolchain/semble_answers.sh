# shellcheck shell=bash
# Sourced by the scenarios that check semble.

# Succeeds when semble finds the query in the workspace. It runs offline and
# with an empty model cache, so it answers only from the pinned local models;
# pipefail, so a semble error isn't hidden by jq.
semble_answers() { # query
  # shellcheck source=/dev/null # written at create time
  (cache=$(mktemp -d) && trap 'rm -rf "$cache"' EXIT \
    && set -o pipefail && . ~/.liza/toolchain/env.sh \
    && HF_HUB_OFFLINE=1 HF_HOME=$cache HF_HUB_CACHE=$cache \
      semble search "$1" "$PWD" --content all \
    | jq -e '.results | length > 0' >/dev/null)
}
