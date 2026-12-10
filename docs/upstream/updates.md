# Take upstream's updates; the SDK pin

## Merge a release tag (D5)

Upstream tags each release `v<x.y.z>`. A fork takes it by a merge:

```
git remote add upstream https://github.com/Jondalar/TRX64U-MC-CoreExample.git   # once
git fetch upstream --tags
git merge v<x.y.z>
git push
```

GitHub's "Sync fork" button does the same with upstream's `main` (not a release).

Upstream changes only upstream paths ([layout.md](layout.md)), so the merge has no conflict in your files. It moves `sdk.pin`,
`blocks/`, `ci/`, `tools/`, `tests/`, `.github/workflows/`, `docs/upstream/`, `.claude/skills/` and `cores/example/`. It changes no file
of `cores/<your core>/`, not `trx64.toml` and not your documents (scenario S7).

Before the merge, `python3 tools/check_ownership.py` lists the upstream paths your fork changed. Those can conflict. After the merge it
lists every override whose upstream file moved (scenario S8).

What can move your bitstream key: a change of a block your core reads, of the build scripts, or of `[vivado] image`. The first run after
the merge then needs Vivado (or a published entry: [build-local.md](build-local.md)). A merge that touches none of them needs none.

New keys in `trx64.toml`: upstream never edits your `trx64.toml`. A new key has a default in `tools/trx64cfg.py`; the release notes name
it. Add it to your file when you want another value.

## The SDK pin (D7)

The SDK of TRX64U MultiCore (headers, base archives, `descrec.py`, `cor_pack.py`, `app_build.py`, the menu simulator) is not in git.
`sdk.pin` names one SDK release of MultiCore's builds repository with every hash:

| Key | What it is |
|---|---|
| `sdk_version`, `sdk_release`, `sdk_repository` | the release |
| `sdk_tarball`, `sdk_tarball_sha256` | the file and its SHA-256 |
| `source_commit` | the MultiCore commit it was built from |
| `base_api`, `abi_major` | the API of the base the app links against |
| `api_headers_sha256`, `base_archive_sha256` | the headers and the base archive |

- `python3 tools/sdk_pin.py --fetch` downloads the tarball, checks it against the pin and unpacks it into `.sdk/`. The build and the
  pipeline do this.
- `python3 tools/sdk_pin.py <release>` writes every value of `sdk.pin` from a release. Upstream does this (never by hand); a fork gets
  the new pin with the merge.
- To try a newer SDK before upstream moves the pin, set `[sdk] release = "<release>"` in `trx64.toml`. The tarball is then checked
  against that release's `SHA256SUMS` only, and the run says so. Remove the key when the merge brings the pin.

An `abi_major` bump means the libraries of the app are linked again; the pipeline does that at every run anyway.
