# The registry

TRX64U MultiCore lists published cores in a registry: the GitHub repository [`trx64-mc/registry`](https://github.com/trx64-mc/registry)
with one TOML entry per core. The host menu reads its index and loads a core from the release asset the entry names, by its SHA-256.
The registry holds no `.cor`: your core stays a release asset of your own repository (or of any other GitHub release; where the file lies
does not matter, the SHA-256 is what the board trusts).

## Register once

In your fork of this repository, on your machine, with the GitHub CLI `gh` logged in:

```
python3 tools/register.py
```

It makes an ed25519 signing key, opens GitHub's page for a new classic token with the scope filled in (you make the token and paste it; it
is not shown), sets the secrets `REGISTRY_TOKEN` and `REGISTRY_SSH_KEY` and the variable `REGISTRY_SSH_PUB` in your repository, sets
`[registry] publish = true` and `maintainer = <your login>` in `trx64.toml` (commit that), starts the workflow
`.github/workflows/registry-register.yml` and deletes the private key from your machine. It refuses to run in the example itself.

The workflow reads the pushed `trx64.toml`, so commit and push the change first: the script stops and says so when the file on GitHub differs, and you start the workflow yourself with `gh workflow run registry-register.yml`.

The workflow (`tools/registry_register.py`) forks the registry into your account when you have no fork and opens a pull request that adds a
`[[maintainer]]` table to the registry's `maintainers.toml`: your login (the token's), your core ids (`cores/<id>/core.toml` of every id in
`[fork] cores`) and the public key. The table is code-owned: the registry's team reviews and merges it. A re-run reuses the open pull
request.

## Every `v*` tag publishes by itself

With `[registry] publish = true`, the push of a tag `v<x.y.z>` runs the job `registry` after the pre-release
(`tools/registry_publish.py <tag>`):

1. It downloads the published pre-release and checks every file against `SHA256SUMS` and the entry (`registry-entry.json`) against the
   `.cor`. A draft or a mismatch gives no entry. Nothing is added to the release.
2. It writes `cores/<id>.toml` (`tools/registry_entry.py toml`) and signs it with `REGISTRY_SSH_KEY`
   (`ssh-keygen -Y sign -n trx64u-mc-registry`, which writes `cores/<id>.toml.sig`).
3. With `REGISTRY_TOKEN` it forks the registry when needed, brings the fork up to date, writes the files on a branch
   `entry-<id>-<version>` and opens the pull request.

`python3 tools/registry_publish.py <tag> --dry-run DIR` does 1 and 2 and writes the files to `DIR`; it sends nothing.

## What lands in the registry, and the two ways

An entry is `cores/<id>.toml` (id, name, kind `core`, state, maintainer, repository, and per part `[t50]` / `[t100]` the version, the
asset's URL, size, SHA-256 and IDCODE) and its `.sig`. `repository` is only the project page. The registry's checks download the file and
compare size and SHA-256 and run `cor_pack.py check` on it.

- **Way 1, the team merges.** Before you are in `maintainers.toml`, or when an entry is unsigned or does more than the way-2 rules allow,
  the pull request waits for the registry's team.
- **Way 2, merged by itself.** Once the registration is merged, the registry's workflow merges your pull request when the checks are green,
  the signature verifies against your key, only your cores change and none is of the kind `host`. A pull request holds at most 10 entries.

`maintainers.toml`, the scripts and the workflows of the registry are always the team's.

## The token

`REGISTRY_TOKEN` must be a **classic** personal access token with the scope `public_repo`. A fine-grained token cannot open a pull
request in a repository whose owner you are not a member of (GitHub documents this); only a classic token with `public_repo` can.
`tools/register.py` rejects a fine-grained token (it starts with `github_pat_`). The token is of your account: the pull requests
come from you.

## Renew a key or a token

Run `python3 tools/register.py` again. It always makes a new key and asks for a new token, replaces the secrets and the variable, and
starts the registration workflow (once `trx64.toml` is pushed). From that moment your repository signs with the new key, but the registry
still holds the old one: the workflow opens a pull request that replaces the key in your table, and until the team merges it, way 2 is off
and your entries wait for the team (way 1). A renewed token alone needs no merge, but the script makes a new key too; when the workflow
finds your table with the same cores and key, it opens nothing. A lost or leaked key: run the script, and tell the team if the leak matters
before the merge. Taking your table out of `maintainers.toml` ends way 2.

## Settings

| `trx64.toml` `[registry]` | Meaning |
|---|---|
| `publish` | `true` once registered: a `v*` tag opens the entry's pull request. `tools/register.py` sets it. |
| `repository` | `trx64-mc/registry` |
| `maintainer` | your GitHub login, as the registry's `maintainers.toml` names you. `tools/register.py` sets it. |
| `state` | `maintained`, `experimental` or `orphaned` |

| Name | Kind | Set by |
|---|---|---|
| `REGISTRY_TOKEN` | secret | `tools/register.py` |
| `REGISTRY_SSH_KEY` | secret | `tools/register.py` |
| `REGISTRY_SSH_PUB` | variable | `tools/register.py` |
