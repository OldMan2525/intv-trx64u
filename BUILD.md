# Build

## On your machine

Linux on x86-64, docker, and your own `vivado-env:2024.1` image (Vivado 2024.1 is not redistributable:
[docs/upstream/runner-local.md](docs/upstream/runner-local.md#the-vivado-env-image)).

```
tools/build_local.sh example
```

builds the bitstream, the app and `build/example/example.cor`, and prints WNS, the size and the SHA-256 of the `.cor`. `--publish`
(with `GITHUB_TOKEN`) also publishes the bitstream under its key, so the pipeline finds it. Details:
[docs/upstream/build-local.md](docs/upstream/build-local.md).

## In the pipeline

Every push runs lint, the app, the `.cor` and the emulator round ([docs/upstream/pipeline.md](docs/upstream/pipeline.md)). This
repository's Vivado host is `none` (`trx64.toml`): its bitstream entries are built and published by hand with `tools/build_local.sh
--publish`.

## Without Vivado

`tools/pack_core.sh example --app-only` links the app. `ci/lint.sh core:example` checks the ports, the stage and the app against the
pinned SDK. `ci/lint.sh tree` checks the configuration, the path ownership, the workflows and the scripts.
