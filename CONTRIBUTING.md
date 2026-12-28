# Contributing to Intellivision

- Open an issue first for anything larger than a fix, then a pull request against `main`.
- A pull request runs lint, the app, the `.cor` (with a bitstream this repository has published) and the emulator round on GitHub's
  runners. It never reaches this repository's Vivado machines; a change of the gateware gets its bitstream after the merge.
- Change files of this core (`cores/intv/`) and this repository's documents. A fix of a gateware
  block of the host (`host/`, `cores/common/`, `vendor/`) or of the SDK belongs into [trx64-mc/sdk-foundation](https://github.com/trx64-mc/sdk-foundation);
  `trx64.sources.toml` and `cores/intv/trx64.sources.toml` name the originals.
- Never commit a ROM, a disk image, firmware or any file you may not distribute. A file from elsewhere keeps its notice and goes into
  [PROVENANCE.md](PROVENANCE.md).
- Commits in English, small, one change each.

By sending a pull request you license your contribution under the GPL-3.0 ([LICENSING.md](LICENSING.md)).
