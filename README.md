# Intellivision

A core for TRX64U MultiCore on the C64 Ultimate and the Ultimate 64 Elite II. Each [release](../../releases/latest) has `intv.cor` for the XC7A50T and `intv_100T.cor` for the XC7A100T;
the second one has not been tested on hardware yet. The core is `cores/intv/`; its ID register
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

A fork of [trx64-mc/core-example](https://github.com/trx64-mc/core-example). Its guides are in [docs/upstream/](docs/upstream/); the last merge from
it is a4132f2 (SDK 0.9.0). From here on the files are this repository's own: how newer blocks and SDKs come in is in
[docs/upstream/updates.md](docs/upstream/updates.md).

## Licence

GPL-3.0 ([LICENSE](LICENSE)). Files copied from elsewhere keep their own notices ([LICENSING.md](LICENSING.md),
[PROVENANCE.md](PROVENANCE.md)).
