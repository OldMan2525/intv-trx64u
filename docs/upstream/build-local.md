# Build on your machine

One command builds the bitstream, the app and the `.cor` of a core. It uses no GitHub access (scenario S2).

## What you need

- Linux on x86-64, docker (BuildKit), about 60 GB of free disk, 16 GB of RAM or more.
- Your own `vivado-env:2024.1` image. Vivado is not redistributable: build the image from your own install
  ([runner-local.md](runner-local.md#the-vivado-env-image)).
- Python 3.8 or newer, git, curl.

The app and the `.cor` are built in the public build image of TRX64U MultiCore (`ci/images.env`, by digest). The pinned SDK is downloaded
once into `.sdk/` (`python3 tools/sdk_pin.py --fetch`).

## The command

```
tools/build_local.sh mycore
```

1. `tools/build_core.sh mycore` runs in your `vivado-env` image. It stages the blocks of `core.toml` and the core (overrides on top) in
   `build/mycore/stage` and runs Vivado there. Output: `build/mycore/out/` (`mycore.bit`, `timing.rpt`, `utilization.rpt`,
   `route_status.rpt`, `vivado.log`, `wns.txt`). Negative WNS stops the build.
2. `ci/bits.py stage` puts the bitstream under its key: `build/mycore/entry/mycore-<key>/`.
3. `tools/pack_core.sh mycore` links the app from the pinned SDK and packs `build/mycore/mycore.cor`. `cor_pack.py check` checks it.

The last lines are the WNS, the `.cor`'s path, its size and its SHA-256.

Options: `--image TAG` (another Vivado image), `--bit FILE` (skip Vivado, pack this bitstream), `--publish` (below).

Single steps:

| Step | Command |
|---|---|
| the stage only, no Vivado | `tools/build_core.sh mycore --stage-only` |
| Vivado until synthesis | `tools/build_core.sh mycore --stop synth` (inside the image) |
| the app only | `tools/pack_core.sh mycore --app-only` |
| the lint of the pipeline | `ci/lint.sh tree`, `ci/lint.sh core:mycore` |
| the bitstream key | `python3 ci/keys.py mycore` (needs the code-hash libraries: `ci/install_codehash.sh DIR`, then `CODE_HASH_LIBS=DIR`) |

## Give the pipeline your bitstream

With Vivado host `none` the pipeline does not run Vivado. It fetches the bitstream by its key from your releases. Publish the entry
that you built:

```
GITHUB_TOKEN=$(gh auth token) tools/build_local.sh mycore --publish
```

The key is computed from the committed files, the build reads the working tree. `--publish` therefore refuses while a file under the
key's paths (`python3 ci/keys.py specs mycore`) is changed or untracked, and names the files; a plain build runs dirty but prints that its
key does not describe the bitstream.

`ci/bits.py publish` checks that the entry is the key of the commit you have checked out and that timing is met. Then it makes the
release `<prefix>bit-mycore-<key>` with the bitstream, the reports, the log, `key` and `SHA256SUMS`. Push the commit first, then publish: the
release points at that commit, and GitHub has to know it. The next run finds the entry by its key and packs the `.cor`.

The key is the normalised content of the files the gateware reads (`ci/keys.py`): comments and documentation do not move it. A push
that changes only comments, the app or `core.toml`'s version needs no new bitstream.

## Load the `.cor`

Copy `mycore.cor` to the `cores/` folder of the USB stick or the SD card of the C64 Ultimate or the Ultimate 64 Elite II and start it
from the MultiCore host menu. See MultiCore's core guide ([multicore/core-guide.md](multicore/core-guide.md)).
