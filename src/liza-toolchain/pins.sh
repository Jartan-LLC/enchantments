# shellcheck shell=bash disable=SC2034
# This Feature's pins: one single-quoted NAME='value' per line under its
# "# pin <kind> <tool>" header, so tooling can parse the file without running
# it. The npm tools are pinned by npm/package-lock.json, which Dependabot
# updates.

# pin asset ast-grep repo=ast-grep/ast-grep
AST_GREP_TAG='0.51.3'
AST_GREP_ASSET_X86_64='app-x86_64-unknown-linux-gnu.zip'
AST_GREP_SHA256_X86_64='22803eb0c5bf83164fb7fd76d4721d355ecf0c8466ef47342c1ec7d80897ca47'
AST_GREP_ASSET_AARCH64='app-aarch64-unknown-linux-gnu.zip'
AST_GREP_SHA256_AARCH64='5b44fd68e78744934b359b07badce347d4197ed50b341d50f1f99d056ecedb08'

# pin asset yq repo=mikefarah/yq
YQ_TAG='v4.54.3'
YQ_ASSET_X86_64='yq_linux_amd64'
YQ_SHA256_X86_64='129534601871538efe0ba4c5e62a34fb1d5f469bcb975c4fddeb467d82974973'
YQ_ASSET_AARCH64='yq_linux_arm64'
YQ_SHA256_AARCH64='89f69310b61b68d1245065a1241d1fc843f7a36cd6103ffd77ad987613bd1b67'

# pin asset rtk repo=rtk-ai/rtk
RTK_TAG='v1.3.0'
RTK_ASSET_X86_64='rtk-x86_64-unknown-linux-musl.tar.gz'
RTK_SHA256_X86_64='cdef84131115926a1a9c42aa4ec24cdadfac430d757f90424d3c07876aa83163'
RTK_ASSET_AARCH64='rtk-aarch64-unknown-linux-gnu.tar.gz'
RTK_SHA256_AARCH64='85f401e991136827a447fa0e0441cf85e69d5ef0b2a99d94a825a9fae3b2192b'

# pin asset mdq repo=yshavit/mdq
MDQ_TAG='v0.10.0'
MDQ_ASSET_X86_64='mdq-linux-x64-musl.tar.gz'
MDQ_SHA256_X86_64='673ed676382f54a21e4381d845236c776b2b71ed8dc1cc3e92cf6d66a39edb07'

# pin asset uv repo=astral-sh/uv
UV_TAG='0.13.14'
UV_ASSET_X86_64='uv-x86_64-unknown-linux-musl.tar.gz'
UV_SHA256_X86_64='9d643b9d7195db774996f9d1eaf6a3ca9e0a48dded21572014cc0b24ef551c26'
UV_ASSET_AARCH64='uv-aarch64-unknown-linux-musl.tar.gz'
UV_SHA256_AARCH64='1ab3f15aa9ab8bb856dc183edd2348e4e0f6ec26733d89e3ebd1de4f4611c66f'

# pin tag-commit scip-search repo=liza-mas/scip-search
SCIP_SEARCH_TAG='v0.3.0'
SCIP_SEARCH_COMMIT='16384a7564ec9b5cf93580c26e4a76618242ee53'

# pin branch-commit stacklit repo=liza-mas/stacklit-cli
STACKLIT_COMMIT='d097d2d13c17112638de1e146165dd055470cc10'

# pin branch-commit functional-clusters repo=liza-mas/functional-clusters
FUNCTIONAL_CLUSTERS_COMMIT='f1ac506508752660214d4a6d35fd33113177a482'

# pin branch-commit mdtoc repo=liza-mas/mdtoc
MDTOC_COMMIT='37712275e36b5aef9c9651e633b1896e22d917f3'

# pin branch-commit bash-policy repo=liza-mas/bash-policy
BASH_POLICY_COMMIT='7260ac81da9bbaad89e1737e68239f0f04a7558e'

# pin hf-model semble-model model=minishlab/blink-code-16M-int8
SEMBLE_MODEL_REVISION='fab6ed20c9564d7c2b285cabcb977b21544bcd2c'
SEMBLE_MODEL_FILE_CONFIG='config.json'
SEMBLE_MODEL_SHA256_CONFIG='829feadfefd9a20c0b23995cbc0d946b49c9b52f055580576d9f305facc55280'
SEMBLE_MODEL_FILE_MODEL='model.safetensors'
SEMBLE_MODEL_SHA256_MODEL='afaf3ca9c7b23fe7f15f2b815b3c506f2aa2440c0d0482a2d5c2e453c09aa625'
SEMBLE_MODEL_FILE_TOKENIZER='tokenizer.json'
SEMBLE_MODEL_SHA256_TOKENIZER='e045b2a8f3fefb32d2a3e3a0b50ef7c9bfa019387513d80cbb17bc4368d964d1'

# pin hf-model semble-sparse-model model=minishlab/shimmer
SEMBLE_SPARSE_MODEL_REVISION='5340bba846fb05cd1f1b8f027f2659f5fdbf2f06'
SEMBLE_SPARSE_MODEL_FILE_CONFIG='config.json'
SEMBLE_SPARSE_MODEL_SHA256_CONFIG='ff7597de95369a44db1ee5e58c77528da375bbf0de27595892f4f8658f49d040'
SEMBLE_SPARSE_MODEL_FILE_MODEL='model.safetensors'
SEMBLE_SPARSE_MODEL_SHA256_MODEL='19c678d93f5680294327eb08cd33d25c96c8393344e7097d7833cb039a187f5d'
SEMBLE_SPARSE_MODEL_FILE_TOKENIZER='tokenizer.json'
SEMBLE_SPARSE_MODEL_SHA256_TOKENIZER='dbe21f216e39951df09e272ebf6627eaea54c9ccc1a3a0ea5c48ba6b6f6c0a35'

# pin node node
NODE_VERSION='v26.15.0'
NODE_SHA256_X86_64='a531f5c08156828506cb0db029ef0ed4c4411482a2961763bcb1408ff2dbc0c0'
NODE_SHA256_AARCH64='7fee839b2ac4e5f1ed4cf56c2e484b317e9ca8e06b7829fa10ba465a98251e67'

# pin go go
GO_VERSION='1.27.5'
GO_SHA256_X86_64='174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91'
GO_SHA256_AARCH64='6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb'

# pin uv-lock semble lock=semble-requirements.txt input=semble.in
SEMBLE_REQUIREMENTS='semble-requirements.txt'
