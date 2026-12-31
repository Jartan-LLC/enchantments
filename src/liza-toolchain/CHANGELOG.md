## Unreleased

### Minor

- `ast-grep`: 0.51.3 → 0.51.4
- `yq`: v4.54.3 → v4.55.1
- `rtk`: v1.3.0 → v1.4.0
- `mdq`: v0.10.0 → v0.11.0
- `uv`: 0.13.14 → 0.14.0
- `scip-search`: v0.3.0 (16384a7564ec) → v0.4.0 (0b01c86e8762)
- `node`: v26.15.0 → v26.15.1
- `semble`: filelock==4.5.1, httpcore2==2.18.1, httpx2==2.18.1, huggingface-hub==2.7.0, model2vec-rs==0.6.0, pyyaml==6.0.4, semble==0.9.1, tqdm==4.70.1, vicinity==0.4.6 → filelock==4.7.0, httpcore2==2.18.2, httpx2==2.18.2, huggingface-hub==2.8.0, model2vec-rs==0.6.1, pyyaml==6.0.5, semble==0.9.2, tqdm==4.70.2, vicinity==0.5.0
  - annotated-types: added 0.8.0
  - filelock: 4.5.1 → 4.7.0
  - httpcore2: 2.18.1 → 2.18.2
  - httpx2: 2.18.1 → 2.18.2
  - huggingface-hub: 2.7.0 → 2.8.0
  - model2vec-rs: 0.6.0 → 0.6.1
  - orjson: removed
  - pydantic: added 2.14.4
  - pydantic-core: added 2.50.5
  - pyyaml: 6.0.4 → 6.0.5
  - semble: 0.9.1 → 0.9.2
  - tqdm: 4.70.1 → 4.70.2
  - typing-inspection: added 0.4.5
  - vicinity: 0.4.6 → 0.5.0

## 1.8.0

- semble's sparse model, Shimmer, is pinned by revision and sha256 and installed in the
  volume, so semble never downloads it at runtime.
- A start warns when one of semble's model folders is gone from the volume, and the next
  create fetches it again. Before, semble's offline searches failed until a pin changed.
- `semble`: anyio==4.15.1, click==8.5.0, filelock==4.2.5, hf-xet==1.8.0, httpcore2==2.16.0, httpx2==2.16.0, huggingface-hub==2.4.0, idna==3.20, model2vec==0.10.0, numpy==2.5.4, packaging==26.3, pyyaml==6.0.3, semble==0.7.1, tree-sitter==0.26.0, wcwidth==0.9.4 → anyio==4.16.0, click==8.5.1, filelock==4.5.1, hf-xet==1.8.2, httpcore2==2.18.1, httpx2==2.18.1, huggingface-hub==2.7.0, idna==3.22, model2vec==0.12.1, numpy==2.5.5, packaging==26.4, pyyaml==6.0.4, semble==0.9.1, tree-sitter==0.26.1, wcwidth==0.9.6
  - anyio: 4.15.1 → 4.16.0
  - click: 8.5.0 → 8.5.1
  - cloudpickle: removed
  - filelock: 4.2.5 → 4.5.1
  - hf-xet: 1.8.0 → 1.8.2
  - httpcore2: 2.16.0 → 2.18.1
  - httpx2: 2.16.0 → 2.18.1
  - huggingface-hub: 2.4.0 → 2.7.0
  - idna: 3.20 → 3.22
  - joblib: removed
  - model2vec: 0.10.0 → 0.12.1
  - model2vec-rs: added 0.6.0
  - numpy: 2.5.4 → 2.5.5
  - packaging: 26.3 → 26.4
  - pyyaml: 6.0.3 → 6.0.4
  - scipy: added 1.18.1
  - semble: 0.7.1 → 0.9.1
  - tree-sitter: 0.26.0 → 0.26.1
  - wcwidth: 0.9.4 → 0.9.6
- semble's embedding model is blink-code-16M-int8, semble's default since 0.7.4, in place of
  potion-code-16M-v2.
- semble skips the files `.git/info/exclude` lists.
- `ast-grep`: 0.51.0 → 0.51.3
- `yq`: v4.54.1 → v4.54.3
- `rtk`: v1.1.0 → v1.3.0
- `uv`: 0.13.6 → 0.13.14
- `node`: v26.13.0 → v26.15.0
- `go`: 1.27.3 → 1.27.5
- `@sourcegraph/scip-typescript`: 0.5.2 → 0.6.2
- `@upstash/context7-mcp`: 4.4.4 → 4.9.9
- npm lock:
  - @bufbuild/protobuf: added 2.17.0
  - @hono/node-server: 1.19.17 → 2.1.11
  - @jridgewell/gen-mapping: added 0.3.13
  - @jridgewell/remapping: added 2.3.5
  - @jridgewell/trace-mapping: 0.3.9 → 0.3.9/0.3.31
  - @modelcontextprotocol/core: 2.3.1 → 2.4.0
  - @modelcontextprotocol/node: 2.1.1 → 2.1.2
  - @modelcontextprotocol/server: 2.3.1 → 2.4.0
  - @scip-code/scip: added 0.10.0
  - @sveltejs/acorn-typescript: added 1.0.13
  - @types/estree: added 1.0.11
  - @typescript/typescript-aix-ppc64: removed
  - @typescript/typescript-darwin-arm64: removed
  - @typescript/typescript-darwin-x64: removed
  - @typescript/typescript-freebsd-arm64: removed
  - @typescript/typescript-freebsd-x64: removed
  - @typescript/typescript-linux-arm: removed
  - @typescript/typescript-linux-arm64: removed
  - @typescript/typescript-linux-loong64: removed
  - @typescript/typescript-linux-mips64el: removed
  - @typescript/typescript-linux-ppc64: removed
  - @typescript/typescript-linux-riscv64: removed
  - @typescript/typescript-linux-s390x: removed
  - @typescript/typescript-linux-x64: removed
  - @typescript/typescript-netbsd-arm64: removed
  - @typescript/typescript-netbsd-x64: removed
  - @typescript/typescript-openbsd-arm64: removed
  - @typescript/typescript-openbsd-x64: removed
  - @typescript/typescript-sunos-x64: removed
  - @typescript/typescript-win32-arm64: removed
  - @typescript/typescript-win32-x64: removed
  - aria-query: added 5.3.1
  - axobject-query: added 4.1.0
  - clsx: added 2.1.1
  - commander: 9.5.0/13.1.0/14.0.3 → 9.5.0/13.1.0/15.1.0
  - dedent-js: added 1.0.1
  - devalue: added 6.0.4
  - esm-env: added 1.2.2
  - esrap: added 2.4.2
  - google-protobuf: 3.21.4/4.0.3 → 3.21.4
  - hono: 4.13.13 → 4.13.24
  - is-reference: added 3.0.3
  - locate-character: added 3.0.0
  - magic-string: added 0.30.21
  - scule: added 1.3.0
  - svelte: added 5.60.2
  - svelte2tsx: added 0.7.65
  - typescript: 6.0.3/7.0.2 → 6.0.3
  - zimmerframe: added 1.1.5

## 1.7.0

- `semble`: filelock==4.2.4, hf-xet==1.7.1 → filelock==4.2.5, hf-xet==1.8.0
  - filelock: 4.2.4 → 4.2.5
  - hf-xet: 1.7.1 → 1.8.0

## 1.6.0

- `semble`: semble==0.7.0 → semble==0.7.1
  - semble: 0.7.0 → 0.7.1
- `semble`: huggingface-hub==2.3.0 → huggingface-hub==2.4.0
  - huggingface-hub: 2.3.0 → 2.4.0

## 1.5.0

- `AGENT_TOOLS.md` follows Liza v0.10.0's: search test sources before
  renaming a symbol or rewording a message, Semble searches with
  `--content all` and read their results in the task's worktree, index
  paths from SessionStart context count in any mode, how far each index
  lags in multi-agent runs, and, for Claude, how to run and wait for a long
  background command.
- semble's install fails rather than build a package from source, as its
  lock is compiled with `--no-build`.
- `rtk`: v1.0.1 → v1.1.0
- `uv`: 0.13.5 → 0.13.6
- `node`: v24.22.1 → v26.13.0
- `semble`: hf-xet==1.7.0 → hf-xet==1.7.1
  - hf-xet: 1.7.0 → 1.7.1
- `@sourcegraph/scip-python`: 0.6.6 → 0.6.8
- `@sourcegraph/scip-typescript`: 0.4.0 → 0.5.2
- npm lock:
  - commander: 9.5.0/12.1.0/13.1.0 → 9.5.0/13.1.0/14.0.3
  - google-protobuf: 3.21.4 → 3.21.4/4.0.3
  - typescript: 5.9.3/7.0.2 → 6.0.3/7.0.2

## 1.4.0

- npm lock:
  - undici: 7.30.0 → 7.30.1
- `uv`: 0.13.1 → 0.13.5
- `stacklit`: 3c0e04153fe1 → d097d2d13c17
- `node`: v24.22.0 → v24.22.1
- `go`: 1.27.2 → 1.27.3
- `semble`: filelock==4.2.1, httpcore2==2.13.1, httpx2==2.13.1, huggingface-hub==2.2.0, wcwidth==0.9.2 → filelock==4.2.4, httpcore2==2.16.0, httpx2==2.16.0, huggingface-hub==2.3.0, wcwidth==0.9.4
  - filelock: 4.2.1 → 4.2.4
  - httpcore2: 2.13.1 → 2.16.0
  - httpx2: 2.13.1 → 2.16.0
  - huggingface-hub: 2.2.0 → 2.3.0
  - wcwidth: 0.9.2 → 0.9.4
- npm lock:
  - body-parser: 2.3.0 → 2.4.0
  - qs: 6.16.0 → 6.17.1

## 1.3.0

- Creating the container no longer re-owns files of another uid in the volume,
  such as your old uid after a rebuild under a new one. It warns with the
  command to take them, and takes nothing while they're there, root's files
  included.
- `semble`: filelock==4.2.0 → filelock==4.2.1
  - filelock: 4.2.0 → 4.2.1
- Each start warns of a tool missing from the volume, and the next create
  installs it again.

## 1.2.0

- `ast-grep`: 0.45.3 → 0.50.0
- `yq`: v4.53.6 → v4.54.1
- `rtk`: v0.50.0 → v1.0.1
- `uv`: 0.12.19 → 0.13.1
- `scip-search`: v0.2.1 (b8c1487bb4cb) → v0.3.0 (16384a7564ec)
- `stacklit`: c8a87a75116e → 3c0e04153fe1
- `node`: v24.21.0 → v24.22.0
- `go`: 1.27.1 → 1.27.2
- `semble`: filelock==4.0.4, hf-xet==1.6.0, huggingface-hub==1.33.0, markupsafe==3.0.3, numpy==2.5.3, orjson==3.12.0, semble==0.6.1, tokenizers==0.23.2, wcwidth==0.9.1 → filelock==4.2.0, hf-xet==1.7.0, huggingface-hub==2.2.0, markupsafe==3.0.4, numpy==2.5.4, orjson==3.13.0, semble==0.6.2, tokenizers==0.23.3, wcwidth==0.9.2
  - certifi: removed
  - filelock: 4.0.4 → 4.2.0
  - hf-xet: 1.6.0 → 1.7.0
  - httpcore: removed
  - httpcore2: added 2.13.1
  - httpx: removed
  - httpx2: added 2.13.1
  - httpx2-jsfetch: added 1.0
  - huggingface-hub: 1.33.0 → 2.2.0
  - markupsafe: 3.0.3 → 3.0.4
  - numpy: 2.5.3 → 2.5.4
  - orjson: 3.12.0 → 3.13.0
  - semble: 0.6.1 → 0.6.2
  - tokenizers: 0.23.2 → 0.23.3
  - truststore: added 0.10.5
  - wcwidth: 0.9.1 → 0.9.2
- The README says what each tool does.
- `context7`: 4.1.1 → 4.4.4
  - @modelcontextprotocol/core: 2.0.0 → 2.3.1
  - @modelcontextprotocol/node: 2.0.0 → 2.1.1
  - @modelcontextprotocol/server: 2.0.0 → 2.3.1 (GHSA-jm63-cq47-j5jp, GHSA-46jr-4wx8-v453, GHSA-rvq5-wwqv-78pq)
  - @opentelemetry/api-logs: 0.221.0 → 0.222.0
  - @opentelemetry/core: 2.10.0, 2.11.0 → 2.11.0
  - @opentelemetry/exporter-prometheus: 0.221.0 → 0.222.0
  - @opentelemetry/instrumentation: 0.221.0 → 0.222.0
  - @opentelemetry/instrumentation-runtime-node: 0.34.0 → 0.35.0
  - @opentelemetry/resources: 2.10.0, 2.11.0 → 2.11.0
  - @opentelemetry/sdk-metrics: 2.10.0, 2.11.0 → 2.11.0
  - cjs-module-lexer: 2.2.1 → 2.3.0
  - es-module-lexer: 3.0.2 → 3.0.4
  - hono: 4.13.9 → 4.13.13 (GHSA-5r4p-p66f-jhc7)
  - import-in-the-middle: 3.5.1 → 3.5.2
  - zod: 4.6.5 → 4.6.7
- `ast-grep`: 0.50.0 → 0.51.0
- `semble`: model2vec==0.9.0, semble==0.6.2 → model2vec==0.10.0, semble==0.7.0
  - model2vec: 0.9.0 → 0.10.0
  - semble: 0.6.2 → 0.7.0

## 1.1.1

- Release downloads checked against a pinned sha256 retry after any error, a reset
  connection included, where the image's curl is 7.71 or later.

## 1.1.0

- `uv`: 0.12.18 → 0.12.19
- `semble`: filelock==4.0.3, vicinity==0.4.5 → filelock==4.0.4, vicinity==0.4.6
  - filelock: 4.0.3 → 4.0.4
  - vicinity: 0.4.5 → 0.4.6

## 1.0.0

- First release.
