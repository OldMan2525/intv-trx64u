# The registry step (off)

TRX64U MultiCore will list published cores in a registry: the GitHub repository `Jondalar/TRX64U-MC-CoreRegistry` with one TOML entry
per core (MultiCore T239.4, T239.4.1). The host menu reads its index and loads a core from the release asset the entry names, by its
SHA-256. **The registry repository does not exist yet.** The step is written and switched off: `trx64.toml` `[registry] publish = false`.

## What is on already

Every pre-release carries `registry-entry.json` (`tools/registry_entry.py write`): id, name, kind `core`, state, maintainer, source
repository, part (`t50` for the XC7A50T, `t100` for the XC7A100T, from the `.cor`'s IDCODE), version, tag, file, the asset's URL, size,
SHA-256, IDCODE, base API. `tools/registry_entry.py check registry-entry.json <id>.cor` checks it against the `.cor` (scenario S9).
`tools/registry_entry.py toml registry-entry.json` prints the registry's `cores/<id>.toml`.

## What the step does when it is on

With `[registry] publish = true`, a tag `v<x.y.z>` runs the job `registry` after the pre-release (`tools/registry_publish.py <tag>`,
MultiCore T239.4.5):

1. It downloads the published pre-release and checks every file against `SHA256SUMS` and the entry against the `.cor`. A draft or a
   mismatch gives no entry. Nothing is added to the release.
2. It writes `cores/<id>.toml`. With the secret `REGISTRY_SSH_KEY` it signs it: `ssh-keygen -Y sign -n trx64u-mc-registry` writes
   `cores/<id>.toml.sig`. The registry checks the signature against its `maintainers.toml`; a trusted maintainer's entry is merged by the
   registry's workflow, any other waits for the registry's owner (T239.4 D13).
3. With the secret `REGISTRY_TOKEN` (a token of your account: contents and pull requests on your fork of the registry) it forks the
   registry when you have no fork, brings the fork's default branch up to the registry's, writes the files on a branch
   `entry-<id>-<version>` and opens the pull request.

`python3 tools/registry_publish.py <tag> --dry-run DIR` does 1 and 2 and writes the files to `DIR`; it sends nothing.

## Settings

| `trx64.toml` `[registry]` | Meaning |
|---|---|
| `publish` | `false` until the registry exists |
| `repository` | `Jondalar/TRX64U-MC-CoreRegistry` |
| `maintainer` | your GitHub login, as `maintainers.toml` of the registry names you |
| `state` | `maintained`, `experimental` or `orphaned` |

Open in MultiCore's T239.4.5 (decisions of the registry's owner, not of this repository): whether the step also runs for the pre-release
of `main`, and which kind of token opens the pull request. The step follows the proposal: tags only, a personal token.
