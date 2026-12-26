# shellcheck shell=bash disable=SC2034
# This Feature's pins: one single-quoted NAME='value' per line under its
# "# pin <kind> <tool>" header, so tooling can parse the file without running
# it. The npm tools are pinned by npm/package-lock.json, which Dependabot
# updates.

# pin asset ast-grep repo=ast-grep/ast-grep
AST_GREP_TAG='0.51.4'
AST_GREP_ASSET_X86_64='app-x86_64-unknown-linux-gnu.zip'
AST_GREP_SHA256_X86_64='d45e3e09868fe7feda84a8d3ea507529c651b5a251e4a39b628a4030180b02e1'
AST_GREP_ASSET_AARCH64='app-aarch64-unknown-linux-gnu.zip'
AST_GREP_SHA256_AARCH64='f69f77886e2facaf1ef953566f2dc50cbdc8a6ee0f491d77bbb213443fc7113b'

# pin asset yq repo=mikefarah/yq
YQ_TAG='v4.55.1'
YQ_ASSET_X86_64='yq_linux_amd64'
YQ_SHA256_X86_64='6e92be74575f4a03255b0aff9f7fcba37071a26c955387d4f62ca21ed4e190e9'
YQ_ASSET_AARCH64='yq_linux_arm64'
YQ_SHA256_AARCH64='69d0349df0e6b6bcedc7261d4672c09169505fbbbce277e4a20dcec8ee7580e9'

# pin asset rtk repo=rtk-ai/rtk
RTK_TAG='v1.4.0'
RTK_ASSET_X86_64='rtk-x86_64-unknown-linux-musl.tar.gz'
RTK_SHA256_X86_64='de84bd34266d0bcf78b7a33c94e603611ad29df3eacf8cc24cec411466d141c9'
RTK_ASSET_AARCH64='rtk-aarch64-unknown-linux-gnu.tar.gz'
RTK_SHA256_AARCH64='cc57c1abe7d087bbcc161143d77551f1040ca07012d94d934d13f9db4f5c09f6'

# pin asset mdq repo=yshavit/mdq
MDQ_TAG='v0.10.0'
MDQ_ASSET_X86_64='mdq-linux-x64-musl.tar.gz'
MDQ_SHA256_X86_64='673ed676382f54a21e4381d845236c776b2b71ed8dc1cc3e92cf6d66a39edb07'

# pin asset uv repo=astral-sh/uv
UV_TAG='0.14.0'
UV_ASSET_X86_64='uv-x86_64-unknown-linux-musl.tar.gz'
UV_SHA256_X86_64='faea6f7a44be208b108a0356a889cad02491e558920276c8622cf8c9d2caca08'
UV_ASSET_AARCH64='uv-aarch64-unknown-linux-musl.tar.gz'
UV_SHA256_AARCH64='b2e6fd5c9810c7a510850c23d53b673c46c38cbdf88c20c20a4e2f2fcc6c699c'

# pin tag-commit scip-search repo=liza-mas/scip-search
SCIP_SEARCH_TAG='v0.4.0'
SCIP_SEARCH_COMMIT='0b01c86e8762b0c0137826f970178c1d0e8ddbfc'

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
NODE_VERSION='v26.15.1'
NODE_SHA256_X86_64='1866b4e5a0116e006cdffd40c32980429760613406df18fa5e8900efd0a662cd'
NODE_SHA256_AARCH64='445cbe20f8dd106dabd470c81bcb0f7758684dac81dc2b68dffcb8af6de927b5'

# pin go go
GO_VERSION='1.27.5'
GO_SHA256_X86_64='174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91'
GO_SHA256_AARCH64='6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb'

# pin uv-lock semble lock=semble-requirements.txt input=semble.in
SEMBLE_REQUIREMENTS='semble-requirements.txt'
