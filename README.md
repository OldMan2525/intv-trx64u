# Intellivision

A core for TRX64U MultiCore on the C64 Ultimate and the Ultimate 64 Elite II (XC7A50T). The core is `cores/intv/`; its ID register
reads `INTV`.

<!-- Say here what the machine is, what works, and what does not work yet. -->

## Get it

The pipeline publishes `intv.cor` as the pre-release `intv-<sha8>` of every push to `main`
([releases](https://github.com/OldMan2525/intellivision-trx64u-dev/releases)). Copy it to `cores/` on the USB stick or the SD card and start it from the MultiCore
host menu. `manifest.json` and `SHA256SUMS` beside it give its SHA-256.

## Build

[BUILD.md](BUILD.md).

## Contribute

[CONTRIBUTING.md](CONTRIBUTING.md).

## Based on

A fork of [Jondalar/TRX64U-MC-CoreExample](https://github.com/Jondalar/TRX64U-MC-CoreExample). Its guides are in [docs/upstream/](docs/upstream/); this repository takes its
updates by merging its release tags ([docs/upstream/updates.md](docs/upstream/updates.md)).

## Licence

GPL-3.0 ([LICENSE](LICENSE)). Files copied from elsewhere keep their own notices ([LICENSING.md](LICENSING.md),
[PROVENANCE.md](PROVENANCE.md)).
