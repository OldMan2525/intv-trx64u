# The pipeline

The pipeline has the form of the Kawari core's (decision D4): a thin `pipeline.yml` and one reusable `matrix.yml`. The lanes come from
data: `ci/dispatch.py` reads `trx64.toml` and `cores/*/core.toml` and prints every list a job takes. No core name and no per-fork value is
in a workflow.

## Triggers

| Event | What runs |
|---|---|
| push to any branch | the matrix |
| push to a branch of `[releases] publish_refs` (default `main`) | the matrix, then the pre-release of each core |
| push of a tag `v<x.y.z>` | the matrix, the pre-release `<core>-v<x.y.z>`, the registry step when it is on |
| pull request from a foreign fork | the matrix on GitHub's runners, Vivado host `none`, no secrets |
| pull request from a branch of this repository | nothing (the push's run covers it) |
| a push of only `*.md`, `docs/`, `.claude/` | nothing |

One run per ref at a time; a newer push waits for the older run.

## The jobs of `matrix.yml`

| Job | Runs on | What it does |
|---|---|---|
| dispatch | GitHub, build image | the plan: lint groups, cores, the key of each core, which keys no release holds, the Vivado host |
| approve | GitHub, environment `vivado` | waits for a reviewer when Vivado must run and the actor is not in `[vivado] approvers` |
| lint | GitHub, build image | `ci/lint.sh tree`, `ci/lint.sh core:<id>` |
| vivado_local | your runner (label `[vivado] runner_label`) | Vivado for each missing key, one at a time |
| hz_start, hz_vivado | GitHub; your rented server | a server from your snapshot, then Vivado for the missing keys |
| bits_publish | GitHub, build image | the new entries as releases `<prefix>bit-<id>-<key>` |
| core | GitHub, build image | per core: the app links first (needs no bitstream), then the entry by key (red with its message when no release holds it), the `.cor`, the artifact `deliver-<id>` |
| emu | GitHub, emulator image | per core: the `.cor`'s app in ue2emu (identified, started, menu opened and closed) |
| summary | GitHub | the table of results |

`pipeline.yml` adds the keeper of the rented server, the pre-release ([releases.md](releases.md)), the registry step
([registry.md](registry.md)) and the result.

## Bitstream keys

`ci/keys.py <id>` hashes the normalised content (`ci/code_hash.py`: comments and documentation drop out) of:

- `blocks/<b>` for each block in `core.toml` `blocks`;
- `cores/<id>/` without `app/`, `sim/`, `logo/` and `core.toml`, overrides included;
- `tools/build_core.sh`, `tools/build_core.tcl`;
- the part, `[vivado] image`, `core.toml`'s `blocks`, `features`, `defs`, `rtl`, `layer2_extra`, and the stage path of each block.

The entry `<id>-<key>` is the release `<prefix>bit-<id>-<key>`. `ci/bits.py` looks for it in `[releases] repository` (empty: this
repository), then in upstream. Vivado runs only for a key no release holds. A key no release holds with Vivado host `none` is red, and
the message says how to build and publish it.

## Vivado hosts (D8)

| `[vivado] host` | Where Vivado runs | Guide |
|---|---|---|
| `none` (default) | never in CI; you publish entries from your machine | [build-local.md](build-local.md) |
| `local` | your self-hosted runner, your `vivado-env` image | [runner-local.md](runner-local.md) |
| `ephemeral` | a rented server per run, from your snapshot | [runner-ephemeral.md](runner-ephemeral.md) |

Rules for both machines of yours:

- Only a push or a dispatch reaches them. A pull request is always host `none`.
- The approval of the environment `vivado` comes first, unless the actor is one of `[vivado] approvers` and started the run himself.
- The runner has one label and no default label. Its job-started hook refuses every job but a push or dispatch run of `pipeline.yml`.
- `ci/check_workflows.py` (lint) is red for any other `runs-on` and for such a job without the guard.

## Images and actions

The build, simulation and emulator images of TRX64U MultiCore are public (`ghcr.io/jondalar/trx64u-build`, `-sim`, `-emu`) and pinned
by digest in `ci/images.env`. The workflows repeat the digests because GitHub reads no file; lint compares them. Every action is
pinned by its commit.

## Secrets and variables

| Name | Kind | Needed for |
|---|---|---|
| `BUILDS_TOKEN` | secret | `[releases] repository` names another repository |
| `HCLOUD_TOKEN`, `EPH_APP_KEY`, `EPH_APP_ID` (variable) | secret, variable | Vivado host `ephemeral` |
| `REGISTRY_TOKEN`, `REGISTRY_SSH_KEY` | secret | the registry step |

The job token (`contents: write`) makes the releases of this repository.

## Run a step by hand

`ci/lane.sh <id> app|fetch|package|deliver|emu` runs one step of a lane on your machine (`CI_BIT_CACHE`, `CI_HANDOFF` name the folders).
