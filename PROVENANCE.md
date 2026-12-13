# Provenance of Intellivision

Where the files of [OldMan2525/intellivision-trx64u-dev](https://github.com/OldMan2525/intellivision-trx64u-dev) come from.

| Path | Source |
|---|---|
| `cores/intv/` | this repository, started from `cores/example/` of [Jondalar/TRX64U-MC-CoreExample](https://github.com/Jondalar/TRX64U-MC-CoreExample) by `tools/new_core.py` |
| everything `ci/upstream.toml` gives to upstream | [Jondalar/TRX64U-MC-CoreExample](https://github.com/Jondalar/TRX64U-MC-CoreExample); each folder's `FROM` names its own source, commit and edits |
| the SDK | not in git: `sdk.pin` names the release of TRX64U MultiCore and its SHA-256 |
| the build, simulation and emulator images | not in git: `ci/images.env` names them by digest |

<!-- List here every file of cores/intv/ that came from elsewhere: source, commit or version, licence, edits. -->

No ROM, disk image or firmware image is in this repository or in a `.cor` it publishes.
