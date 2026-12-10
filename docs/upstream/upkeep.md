# Upkeep: how upstream follows TRX64U MultiCore (D13, D15)

This page is for the maintainers of `Jondalar/TRX64U-MC-CoreExample` itself. A fork does not need it.

## What comes from MultiCore

`tools/sync_manifest.toml` names every file upstream takes from `Jondalar/TRX64U-MultiCore`:

- the blocks (`blocks/<name>/`) and the stage path of each;
- the copies outside `blocks/`: the code normaliser of the keys and the emulator scripts (`ci/`), `tools/ue2emu_core.py`, the emulator
  round (`tests/coreapp/emu/`), MultiCore's guides (`docs/upstream/multicore/`), the C64U gateware skill;
- the edits those copies get, each with the exact text it replaces.

## The sync

```
python3 tools/sync_from_multicore.py <MultiCore commit> [--multicore <checkout>]
```

copies the files at that commit, applies the edits and writes each folder's `FROM` (commit, files, edits). An edit whose text is not
there exactly once stops the sync: the source moved, renew the edit. `--check` writes nothing and exits 1 when a file would change.

Then `python3 tools/sdk_pin.py <the release's SDK>` moves `sdk.pin` (scenario S11).

## The flow at a MultiCore release (D13, D15)

1. A MultiCore release tag starts a job in MultiCore's pipeline. It runs the sync and the SDK pin in a checkout of this repository and
   opens a pull request here. (That job is MultiCore's; it needs a token with contents and pull requests write on this repository.)
2. This repository's pipeline runs on the pull request: lint, the example's `.cor` with the new SDK, the emulator round. A red pull
   request shows a broken SDK before any fork takes it (D15).
3. The maintainer merges it. When the sync moved the example's key, the first run on `main` needs Vivado or a published entry.
4. The maintainer tags `v<x.y.z>`. Forks merge that tag ([updates.md](updates.md)).

## What is not synced

`ci/ephemeral/` and `vivado/` come from the Kawari core (their `FROM`); a fix goes there first and is copied by hand. Upstream's own
scripts (`ci/*.py`, `ci/lane.sh`, `ci/lint.sh`, `tools/*`, the workflows) are written here.

## Contributions from forks

Forks send what they learn about upstream's paths back by pull request (D13): Kawari first, then the TRX64U firmware, then new cores. A
change of a synced file goes to MultiCore, then comes here by the sync.

## Rules for upstream

- Never change a fork path (`ci/upstream.toml`; `tools/check_ownership.py` is red for it). A new key of `trx64.toml` gets a default in
  `tools/trx64cfg.py`.
- Never commit a ROM, a disk image, a Kickstart or a private file. Never copy Gideon's UltiSID, Copper, low-pass filter or sampler
  sources (the sync refuses their paths).
