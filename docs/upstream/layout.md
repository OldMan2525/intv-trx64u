# Layout, path ownership, blocks and overrides

## The tree

| Path | Owner | What it holds |
|---|---|---|
| `.github/workflows/` | upstream | `pipeline.yml`, `matrix.yml`, `vivado-sweep.yml` ([pipeline.md](pipeline.md)) |
| `ci/` | upstream | the lane scripts, the dispatcher, the keys, the releases, `ci/ephemeral/` |
| `runners/local/`, `vivado/` | upstream | the self-hosted runner and the recipe of the `vivado-env` image |
| `blocks/` | upstream | the MultiCore files a core is built from, each folder with `FROM` |
| `sdk.pin` | upstream | the SDK release, with every hash ([updates.md](updates.md)) |
| `tools/` | upstream | `new_core.py`, the build, `sdk_pin.py`, `registry_entry.py`, `check_ownership.py`, the sync |
| `tests/` | upstream | the emulator round of a core lane |
| `cores/example/` | upstream | the example core ([example-core.md](example-core.md)) |
| `docs/upstream/` | upstream | these guides and the templates of the five documents |
| `.claude/skills/` | upstream | the MultiCore framework skill and the C64U gateware skill |
| `trx64.toml` | fork | the one configuration file |
| `cores/<id>/` | fork | your core: `core.toml`, `layer2_<id>.v`, `rtl/`, `app/`, `override/` |
| `README.md`, `BUILD.md`, `CONTRIBUTING.md`, `PROVENANCE.md`, `LICENSING.md`, `docs/` outside `upstream/` | fork | your documents |

`ci/upstream.toml` is the table. The first pattern that matches a path decides; a path that no pattern matches is the fork's.
Upstream changes only upstream paths, and a fork changes only fork paths. Then a merge of an upstream tag has no conflict (D5).

`python3 tools/check_ownership.py` checks it:

- In upstream it is red for a commit that changes a fork path. Upstream creates the seeds once and never changes them.
- In a fork it lists every upstream path the fork changed since the last upstream tag it merged, and every override whose upstream
  file moved. Those are the files that can conflict at the next merge. `--strict` makes such a change red.

## `trx64.toml`

Every value that differs between forks is in this file; no script holds one. A key you leave out takes its default
(`tools/trx64cfg.py`). `python3 tools/trx64cfg.py json` shows the whole configuration with the defaults. `check` finds an unknown key or a
wrong type.

| Section | Keys |
|---|---|
| `[fork]` | `name`, `cores` (the cores the pipeline builds) |
| `[releases]` | `repository` (empty: this repository), `tag_prefix`, `keep_prereleases`, `publish_refs` |
| `[vivado]` | `host` (`none`, `local`, `ephemeral`), `runner_label`, `image`, `approvers` (GitHub user ids), `timeout_minutes` |
| `[ephemeral]` | `types`, `locations`, `cap_minutes`, `snapshot_selector` |
| `[sdk]` | `release` (empty: `sdk.pin`; else an SDK release to try before you move the pin) |
| `[registry]` | `publish` (off), `repository`, `maintainer`, `state` |

## `core.toml`

One flat table per core: `id`, `name`, `short` (1 to 4 letters, digits, `+`, `/` or `.`: the `.cor`'s short name), `version`, `experimental`, `blocks`, `features`, `defs`, `rtl`, `icon`, and
`layer2_extra` when an override of the host top adds ports. `blocks` names the folders of `blocks/` the gateware reads. A change in
another block does not move the core's bitstream key.

## Blocks

`blocks/<name>/` is a copy of MultiCore files at one commit. `FROM` names the commit, the files and the edits. `tools/sync_from_multicore.py`
writes both ([upkeep.md](upkeep.md)). Nobody edits a block file by hand.

| Block | Stage path | What it is |
|---|---|---|
| `host` | `host/` | the host top, HDMI, the A/V port, DDR2, the RISC-V system, USB, network, buttons, the ICAP loader, the pins |
| `common` | `cores/common/` | the TRX register files, the IEC bus, the drive the host's system instantiates, the A/V port encoder |
| `gideon` | `vendor/gideon/` | the parts of Gideon's 1541ultimate tree the host reads |
| `icepi` | `vendor/icepi/` | the third-party files the host reads |
| `tools` | `tools/` | `vivado_lib.tcl` and the like |
| `ddt` | `blocks/ddt/` | the register block, the frame writer and the raster of the example |
| `contract` | `contract/` | the 247 ports of `layer2` and their version |

`tools/build_core.sh` builds the stage in MultiCore's shape, so the copied files keep their relative paths and need no edit.

## Overrides (D6)

A core that must change a block file puts its version in `cores/<id>/override/<block>/<path>`. The build copies it over the block
file and prints one line for it. The override is part of the core's bitstream key.

When upstream changes the file under your override, your version stays in the build. `tools/check_ownership.py` in your fork names the
override and the `FROM` that moved. Compare the two and carry upstream's change into your override, or keep yours.

An override of `host/top.v` that adds ports to `layer2` lists them in `core.toml` `layer2_extra`.
