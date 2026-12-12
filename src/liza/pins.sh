# shellcheck shell=bash disable=SC2034
# This Feature's pins: one single-quoted NAME='value' per line under its
# "# pin <kind> <tool>" header, so tooling can parse the file without running
# it. Asset names are templates: {tag} is the tag, {version} the tag without
# its leading v.

# pin asset liza repo=liza-mas/liza
LIZA_TAG='v0.10.0'
LIZA_COMMIT='5d70efca300e5c00df93063ebde849fc747b7f27'
LIZA_ASSET_X86_64='liza-{version}-linux-amd64.tar.gz'
LIZA_SHA256_X86_64='0b44c5a73f1b4331ce16755c72ac9328c84b21bed0f94a7a207ca746999bf5c5'
LIZA_ASSET_AARCH64='liza-{version}-linux-arm64.tar.gz'
LIZA_SHA256_AARCH64='eda82bb3acdc1944d3ab18622457546b4d900ce7ac134e418404c3e14b7927ca'

# pin asset ripgrep repo=BurntSushi/ripgrep
RG_TAG='16.0.0'
RG_ASSET_X86_64='ripgrep-{version}-x86_64-unknown-linux-musl.tar.gz'
RG_SHA256_X86_64='54268ab4643c00a290a29b0086066d64b3f56236dd805ec64629a86f9bd29fd0'
RG_ASSET_AARCH64='ripgrep-{version}-aarch64-unknown-linux-musl.tar.gz'
RG_SHA256_AARCH64='374f1886be881e8e8683d7107278f7af1b6017fda75eb97de71f5783f42b0110'

# pin asset pre-commit-uv repo=astral-sh/uv
PRE_COMMIT_UV_TAG='0.13.13'
PRE_COMMIT_UV_ASSET_X86_64='uv-x86_64-unknown-linux-musl.tar.gz'
PRE_COMMIT_UV_SHA256_X86_64='926d1122d4033fc7ff0d710d65430d98fdb2fad1fd527ee7fb78ad244910a271'
PRE_COMMIT_UV_ASSET_AARCH64='uv-aarch64-unknown-linux-musl.tar.gz'
PRE_COMMIT_UV_SHA256_AARCH64='f6eab0649a3544e687ef5ecacac27130054fbbb53251f9bc97302bd10cd95fbe'

# pin uv-python pre-commit-python uv=pre-commit-uv
PRE_COMMIT_PYTHON_VERSION='3.12.16'

# pin uv-lock pre-commit lock=pre-commit-requirements.txt input=pre-commit.in
PRE_COMMIT_REQUIREMENTS='pre-commit-requirements.txt'
