# Start a fork

This guide makes a fork of TRX64U-MC-CoreExample into the repository of your own core.

## 1. Fork and rename the example

1. Fork `Jondalar/TRX64U-MC-CoreExample` on GitHub. Clone your fork.
2. Run `python3 tools/new_core.py mycore --name "My Core"`. Options: `--four-cc MYCR` (the four characters of the core's ID register),
   `--repo owner/name` (default: the URL of `origin`).
3. The tool does this:
   - It copies `cores/example/` to `cores/mycore/` and renames the module, the ID and the app's names.
   - It writes `cores = ["mycore"]` into `trx64.toml`.
   - It renders `README.md`, `BUILD.md`, `CONTRIBUTING.md`, `PROVENANCE.md` and `LICENSING.md` from `docs/upstream/templates/`.
4. Check the ports: `python3 tools/layer2_ports.py check mycore`.
5. Commit `cores/mycore`, `trx64.toml` and the five documents. Push.

Do not delete `cores/example/`. It is upstream's folder. A merge of an upstream release keeps it current, and its tests stay green.

## 2. Settings of the fork on GitHub

| Setting | Where | Why |
|---|---|---|
| Actions enabled | Actions tab | GitHub disables workflows in a new fork |
| Workflow permissions: leave at read | Settings, Actions, General | the jobs that write (the bitstream entries, the pre-release) ask for `contents: write` themselves; no other job can write |
| Environment `vivado` with required reviewers | Settings, Environments | a push of a person not in `[vivado] approvers` waits for this approval before Vivado runs |
| Fork pull request workflows: require approval | Settings, Actions, General | a foreign pull request runs only GitHub's runners, never yours; approval keeps its minutes in check |

Without the environment `vivado`, GitHub creates it at the first use without reviewers.

## 3. The first run

The first run of a new core is red in the job of its lane. The message names the missing bitstream entry. A new fork has no Vivado
(`trx64.toml` `[vivado] host = "none"`, decision D8). Do one of these:

- Build the bitstream on your machine and publish its entry: `tools/build_local.sh mycore --publish` ([build-local.md](build-local.md)).
- Give the pipeline a Vivado: a self-hosted runner ([runner-local.md](runner-local.md)) or a rented server
  ([runner-ephemeral.md](runner-ephemeral.md)).

Then run the pipeline again. It fetches the entry by its key and packs `mycore.cor`. A push to `main` publishes the pre-release
`mycore-<sha8>` ([releases.md](releases.md)).

A fork that does not change the example's gateware fetches upstream's entry of `example`: the key is the same.

## 4. Keep in step

Merge upstream's release tags ([updates.md](updates.md)). Send what you improve in upstream's paths back by pull request.
