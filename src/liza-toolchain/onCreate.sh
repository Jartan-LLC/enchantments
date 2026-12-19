#!/bin/bash
# onCreateCommand, as the remote user: install Liza's agent toolchain, every
# tool pinned, into the liza Feature's volume. It writes only through the
# mount, never through ~/.liza, which liza's onCreate links and may not have
# yet. Each tool records its pin in bin/.pins, so a re-run installs only what
# changed, and a failed tool is retried on the next create.
# shellcheck source-path=SCRIPTDIR
set -u
here=$(dirname "$(readlink -f "$0")")
# shellcheck source=record_failure.sh
. "$here/record_failure.sh"
# shellcheck source=volume_owner.sh
. "$here/volume_owner.sh"
# shellcheck source=fetch_verified.sh
. "$here/fetch_verified.sh"
# shellcheck source=install_asset.sh
. "$here/install_asset.sh"
# shellcheck source=pins.sh
. "$here/pins.sh"
# shellcheck source=tools.sh
. "$here/tools.sh" # mount, npm_tools, retry
id=liza-toolchain
bin=$mount/bin
lib=$mount/lib
pins=$bin/.pins

# The volume is liza's: without it, there's nowhere to install.
if [ ! -d /usr/local/share/enchantments/liza ]; then
  record_failure "$id" "liza-toolchain without liza: nothing installed"
  exit 0
fi
case "$(uname -m)" in
  x86_64 | amd64) arch=X86_64 goarch=amd64 node_arch=x64 ;;
  aarch64 | arm64) arch=AARCH64 goarch=arm64 node_arch=arm64 ;;
  *)
    record_failure "$id" "unsupported architecture $(uname -m); nothing" \
      "installed"
    exit 0
    ;;
esac
problem=$(fix_volume_owner "$mount" "the toolchain's install may fail") \
  || record_failure "$id" "$problem"
if ! mkdir -p "$bin" "$lib" "$pins"; then
  record_failure "$id" "can't write to $mount; nothing installed"
  exit 0
fi

# Prints this architecture's value of a per-arch pin.
pinned() { # name
  local name=${1}_$arch
  echo "${!name}"
}

# Prints a tool's pin as bin/.pins records it. The architecture is part of the
# record, since the volume outlives the image.
pin_record() { # pin
  echo "$1 $arch"
}

# Succeeds when the tool's recorded pin matches and its files are there, so a
# file gone from the volume is installed again.
pin_current() { # tool pin
  [ "$(cat "$pins/$1" 2>/dev/null)" = "$(pin_record "$2")" ] \
    && tool_installed "$1"
}

# Runs an installer unless the tool's pin is current. A failure is recorded and
# leaves the pin unrecorded.
install_pinned() { # tool pin installer...
  local tool=$1 pin=$2
  pin_current "$tool" "$pin" && return 0
  echo "Installing $tool ($pin)..."
  if "${@:3}"; then
    pin_record "$pin" >"$pins/$tool"
  else
    record_failure "$id" "$tool install failed (download, digest mismatch" \
      "or build error); $retry"
    return 1
  fi
}

# Installs a release binary into bin, from its pins.sh entry: <prefix>_TAG and
# the per-arch <prefix>_ASSET and <prefix>_SHA256.
release_tool() { # tool repo prefix member
  local tag=${3}_TAG
  tag=${!tag}
  install_pinned "$1" "$tag" install_asset \
    "https://github.com/$2/releases/download/$tag/$(pinned "${3}_ASSET")" \
    "$(pinned "${3}_SHA256")" "$4" "$bin/$1"
}

if command -v unzip >/dev/null; then
  release_tool ast-grep ast-grep/ast-grep AST_GREP ast-grep
else
  record_failure "$id" "ast-grep ships as a zip, and this image has no" \
    "unzip; install it, then $retry"
fi
release_tool yq mikefarah/yq YQ ""
release_tool rtk rtk-ai/rtk RTK rtk
# rtk's only arm64 build is glibc-linked. Without its pin, each create retries.
if [ -e "$bin/rtk" ] && ! "$bin/rtk" --version >/dev/null 2>&1; then
  rm -f "$bin/rtk" "$pins/rtk"
  record_failure "$id" "rtk $RTK_TAG doesn't run here (its arm64 build" \
    "needs glibc 2.39 or later), so it's removed, and left out of" \
    "$HOME/.liza/AGENT_TOOLS.md"
fi
# mdq publishes no arm64 Linux build, and nothing depends on it.
[ "$arch" = X86_64 ] && release_tool mdq yshavit/mdq MDQ mdq

# Built from source at a pinned commit, whose go.sum fixes the dependencies,
# with a pinned Go fetched only when one is stale and deleted afterwards.
go_tools=(
  "stacklit liza-mas/stacklit-cli $STACKLIT_COMMIT"
  "scip-search liza-mas/scip-search $SCIP_SEARCH_COMMIT"
  "functional-clusters liza-mas/functional-clusters $FUNCTIONAL_CLUSTERS_COMMIT"
  "mdtoc liza-mas/mdtoc $MDTOC_COMMIT"
  "bash-policy liza-mas/bash-policy $BASH_POLICY_COMMIT"
)
stale=()
for entry in "${go_tools[@]}"; do
  read -r tool repo commit <<<"$entry"
  pin_current "$tool" "$commit" || stale+=("$entry")
done

# shellcheck disable=SC2329 # run through install_pinned
go_build() { # tool repo commit
  local src
  src=$(mktemp -d -p "$gotmp") || return 1
  git -C "$src" init -q \
    && git -C "$src" fetch -q --depth 1 "https://github.com/$2" "$3" \
    && git -C "$src" checkout -q FETCH_HEAD \
    && (cd "$src" && CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS=-mod=readonly \
      GOPATH="$gotmp/gopath" GOCACHE="$gotmp/cache" \
      GOMODCACHE="$gotmp/gopath/pkg/mod" \
      "$gotmp/go/bin/go" build -trimpath -o "$bin/$1" "./cmd/$1")
}

if [ "${#stale[@]}" -gt 0 ]; then
  go_url=https://dl.google.com/go/go$GO_VERSION.linux-$goarch.tar.gz
  if gotmp=$(mktemp -d) \
    && fetch_verified "$go_url" "$(pinned GO_SHA256)" "$gotmp/go.tar.gz" \
    && tar -xzf "$gotmp/go.tar.gz" -C "$gotmp" --no-same-owner; then
    for entry in "${stale[@]}"; do
      read -r tool repo commit <<<"$entry"
      install_pinned "$tool" "$commit" go_build "$tool" "$repo" "$commit"
    done
  else
    record_failure "$id" "Go $GO_VERSION couldn't be fetched or unpacked," \
      "so the Go tools weren't built; $retry"
  fi
  # The module cache is read-only.
  if [ -n "${gotmp:-}" ]; then
    chmod -R u+w "$gotmp"
    rm -rf "$gotmp"
  fi
fi

# A private Node runs scip-python, scip-typescript and context7, through
# wrappers in bin, so no Node lands on PATH.
# shellcheck disable=SC2329 # run through install_pinned
node_tools() {
  local tmp rc tool target
  local name=node-$NODE_VERSION-linux-$node_arch.tar.gz
  tmp=$(mktemp -d) || return 1
  fetch_verified "https://nodejs.org/dist/$NODE_VERSION/$name" \
    "$(pinned NODE_SHA256)" "$tmp/node.tar.gz" \
    && rm -rf "$lib/node" && mkdir -p "$lib/node" "$lib/npm" \
    && tar -xzf "$tmp/node.tar.gz" -C "$lib/node" --strip-components=1 \
      --no-same-owner \
    && cp "$here/npm/package.json" "$here/npm/package-lock.json" "$lib/npm/" \
    && (cd "$lib/npm" && PATH="$lib/node/bin:$PATH" \
      npm_config_cache="$tmp/npm-cache" "$lib/node/bin/npm" ci \
      --ignore-scripts --no-audit --no-fund --no-update-notifier \
      --loglevel=error)
  rc=$?
  rm -rf "$tmp"
  [ "$rc" -eq 0 ] || return "$rc"
  for tool in "${npm_tools[@]}"; do
    target=$(readlink -f "$lib/npm/node_modules/.bin/$tool") \
      && printf '#!/bin/sh\nexec %s %s "$@"\n' "$lib/node/bin/node" \
        "$target" >"$bin/$tool" \
      && chmod 755 "$bin/$tool" \
      || return 1
  done
}
lock_sum=$(sha256sum <"$here/npm/package-lock.json" | cut -d' ' -f1)
install_pinned npm-tools "$NODE_VERSION $lock_sum" node_tools

# A private uv builds semble's venv, whose interpreter it downloads into the
# volume, so the venv never depends on the image's Python.
uv_asset=$(pinned UV_ASSET)
install_pinned uv "$UV_TAG" install_asset \
  "https://github.com/astral-sh/uv/releases/download/$UV_TAG/$uv_asset" \
  "$(pinned UV_SHA256)" "${uv_asset%.tar.gz}/uv" "$lib/uv/uv"

# Replaces a directory with a Hugging Face model's files, fetched from its
# pins.sh entry: <prefix>_REVISION, and <prefix>_FILE_<key> and
# <prefix>_SHA256_<key> for each key. The files go to a sibling directory
# first, so a failed fetch keeps the model already there.
# shellcheck disable=SC2329 # run through semble_tool
fetch_model() { # repo prefix dir key...
  local revision=${2}_REVISION new=$3.new key file sha256
  rm -rf "$new" && mkdir -p "$new" || return 1
  for key in "${@:4}"; do
    file=${2}_FILE_$key sha256=${2}_SHA256_$key
    if ! fetch_verified \
      "https://huggingface.co/$1/resolve/${!revision}/${!file}" \
      "${!sha256}" "$new/${!file}"; then
      rm -rf "$new"
      return 1
    fi
  done
  rm -rf "$3" && mv "$new" "$3"
}

# Both models are fetched at pinned revisions, so semble never downloads at
# runtime: env.append points SEMBLE_MODEL_NAME and SEMBLE_SPARSE_MODEL_NAME at
# them.
# shellcheck disable=SC2329 # run through install_pinned
semble_tool() {
  local tmp rc
  [ -x "$lib/uv/uv" ] || return 1
  tmp=$(mktemp -d) || return 1
  # No uv.toml or pyproject.toml of the workspace may steer this install.
  local -x UV_NO_CONFIG=1
  UV_CACHE_DIR=$tmp UV_PYTHON_INSTALL_DIR=$lib/python \
    "$lib/uv/uv" venv -q --clear --managed-python --python 3.12 \
    "$lib/semble" \
    && UV_CACHE_DIR=$tmp "$lib/uv/uv" pip install -q \
      --python "$lib/semble/bin/python" --no-build --require-hashes \
      -r "$here/$SEMBLE_REQUIREMENTS" \
    && ln -sfn "$lib/semble/bin/semble" "$bin/semble"
  rc=$?
  rm -rf "$tmp"
  [ "$rc" -eq 0 ] || return "$rc"
  fetch_model minishlab/blink-code-16M-int8 SEMBLE_MODEL "$lib/semble-model" \
    CONFIG MODEL TOKENIZER \
    && fetch_model minishlab/shimmer SEMBLE_SPARSE_MODEL \
      "$lib/semble-sparse-model" CONFIG MODEL TOKENIZER
}
requirements_sum=$(sha256sum <"$here/$SEMBLE_REQUIREMENTS" | cut -d' ' -f1)
semble_pin="$requirements_sum $SEMBLE_MODEL_REVISION"
semble_pin+=" $SEMBLE_SPARSE_MODEL_REVISION $UV_TAG"
install_pinned semble "$semble_pin" semble_tool
exit 0
