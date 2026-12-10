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

The sync runs by hand today (`tools/sync_from_multicore.py`, `tools/sdk_pin.py` above). The job that does it at a release is **not built
yet**: it is a job of MultiCore's release pipeline, planned, and this is what it needs.

| What | Value |
|---|---|
| Trigger | a MultiCore release tag (the tag Alex creates; D28 of T239.1) |
| Where it runs | MultiCore's pipeline, after the release's SDK is published (it reads the release's SDK version) |
| Step 1 | check out `Jondalar/TRX64U-MC-CoreExample` `main` on a branch `sync/<MultiCore tag>` |
| Step 2 | `python3 tools/sync_from_multicore.py <the tag's commit> --multicore <MultiCore checkout>` |
| Step 3 | `python3 tools/sdk_pin.py <the release's SDK release>` |
| Step 4 | push the branch, open the pull request (title and body name the tag, the MultiCore commit and the SDK release) |
| Credential | a token, or a GitHub App installation, with `contents: write` and `pull-requests: write` on `Jondalar/TRX64U-MC-CoreExample` only |
| Secret | stored in MultiCore (repository or the environment of the release job) as `EXAMPLE_SYNC_TOKEN`; the default `GITHUB_TOKEN` of MultiCore's run cannot write to another repository |

A pull request made with `GITHUB_TOKEN` does not start workflows, so the credential must be a personal or App token, or the pull request's
pipeline run never starts.

After the pull request exists:

1. This repository's pipeline runs on it: lint, the example's `.cor` with the new SDK, the emulator round. A red pull request shows a
   broken SDK before any fork takes it (D15).
2. The maintainer merges it. When the sync moved the example's key, the first run on `main` needs Vivado or a published entry.
3. The maintainer tags `v<x.y.z>`. Forks merge that tag ([updates.md](updates.md)).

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
