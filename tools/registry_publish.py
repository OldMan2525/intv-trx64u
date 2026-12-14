#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The registry step of a release (MultiCore T239.4.5, its proposal; off until trx64.toml [registry] publish = true): the entry of a
published release goes to the registry by a pull request from the maintainer's own account, signed when his key is set.

    python3 tools/registry_publish.py <release tag> [--dry-run DIR]

1. The release must be published (not a draft) in [releases] repository (empty: this one) and hold <id>.cor, registry-entry.json and
   SHA256SUMS; every file is downloaded and checked against SHA256SUMS, and the entry against the .cor (tools/registry_entry.py check).
   Nothing is added to the release or changed in it.
2. cores/<id>.toml of the registry (tools/registry_entry.py toml); with REGISTRY_SSH_KEY (a private key, from a secret) also
   cores/<id>.toml.sig: `ssh-keygen -Y sign -n trx64u-mc-registry` (the registry checks it against its maintainers.toml).
3. With REGISTRY_TOKEN (a classic token of the maintainer's account, scope public_repo: a fine-grained token cannot open a pull request in
   a repository of another owner): his fork of
   [registry] repository (made when missing, its default branch brought up to the registry's), a branch entry-<id>-<version>, the two files,
   and the pull request against the registry. Without REGISTRY_TOKEN it stops red. --dry-run DIR writes the files to DIR and sends nothing.
"""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "ci"))
import ghrel  # noqa: E402
import registry_entry  # noqa: E402
import trx64cfg  # noqa: E402

NAMESPACE = "trx64u-mc-registry"


def die(msg):
    raise SystemExit("registry_publish: " + msg)


def fetch(tag, d):
    cfg = trx64cfg.load(strict=True)[0]
    repo = cfg["releases"]["repository"] or os.environ.get("GITHUB_REPOSITORY") or die("no GITHUB_REPOSITORY")
    api = ghrel.Api(repo)
    rel = api.release(tag)
    if not rel or rel.get("draft"):
        die("%s is not a published release of %s" % (tag, repo))
    try:
        api.download(rel, d)
    except ghrel.Error as e:
        die(str(e))
    cors = [f for f in os.listdir(d) if f.endswith(".cor")]
    if len(cors) != 1 or not os.path.exists(os.path.join(d, "registry-entry.json")):
        die("%s holds %s: one .cor and registry-entry.json wanted" % (tag, sorted(os.listdir(d))))
    if registry_entry.check(os.path.join(d, "registry-entry.json"), os.path.join(d, cors[0])) != 0:
        die("the entry of %s is not its .cor's" % tag)
    return json.load(open(os.path.join(d, "registry-entry.json")))


def sign(path):
    key = os.environ.get("REGISTRY_SSH_KEY", "")
    if not key:
        print("registry_publish: no REGISTRY_SSH_KEY: the entry goes unsigned (the registry leaves it for its owner)")
        return None
    with tempfile.TemporaryDirectory() as td:
        k = os.path.join(td, "key")
        fd = os.open(k, os.O_WRONLY | os.O_CREAT, 0o600)
        os.write(fd, key.encode() + (b"" if key.endswith("\n") else b"\n"))
        os.close(fd)
        r = subprocess.run(["ssh-keygen", "-Y", "sign", "-f", k, "-n", NAMESPACE, path], capture_output=True, text=True)
        if r.returncode != 0:
            die("ssh-keygen -Y sign: %s" % r.stderr.strip())
    return path + ".sig"


def fork_ready(api, reg):
    """The maintainer's fork of the registry `reg` (made when missing, its default branch brought up to the registry's):
    (login of the token, default branch, the registry's head sha, the fork's name)."""
    me = api.call("GET", "user")["login"]
    base = api.call("GET", "repos/%s" % reg)["default_branch"]
    fork = "%s/%s" % (me, reg.split("/")[1])
    if not api.call("GET", "repos/%s" % fork):
        api.call("POST", "repos/%s/forks" % reg, {"default_branch_only": True})
        for _ in range(30):
            if api.call("GET", "repos/%s/git/ref/heads/%s" % (fork, base)):
                break
            time.sleep(5)
    api.call("POST", "repos/%s/merge-upstream" % fork, {"branch": base})
    head = api.call("GET", "repos/%s/git/ref/heads/%s" % (reg, base))["object"]["sha"]
    return me, base, head, fork


def reset_branch(api, fork, branch, head):
    """The branch of the fork at `head` (made, or moved there)."""
    if api.call("GET", "repos/%s/git/ref/heads/%s" % (fork, branch)):
        api.call("PATCH", "repos/%s/git/refs/heads/%s" % (fork, branch), {"sha": head, "force": True})
    else:
        api.call("POST", "repos/%s/git/refs" % fork, {"ref": "refs/heads/" + branch, "sha": head})


def pull_request(e, files):
    token = os.environ.get("REGISTRY_TOKEN", "")
    if not token:
        die("no REGISTRY_TOKEN (a classic token of the maintainer's account, scope public_repo; docs/upstream/registry.md)")
    reg = trx64cfg.load(strict=True)[0]["registry"]["repository"]
    api = ghrel.Api(reg, token=token)
    me, base, head, fork = fork_ready(api, reg)
    branch = re.sub(r"[^A-Za-z0-9._-]", "-", "entry-%s-%s" % (e["id"], e["version"]))
    reset_branch(api, fork, branch, head)
    for dest, src in files:
        cur = api.call("GET", "repos/%s/contents/%s?ref=%s" % (fork, dest, branch))
        body = {"message": "%s %s: %s" % (e["id"], e["version"], dest), "branch": branch,
                "content": base64.b64encode(open(src, "rb").read()).decode()}
        if cur:
            body["sha"] = cur["sha"]
        api.call("PUT", "repos/%s/contents/%s" % (fork, dest), body)
    pr = api.call("POST", "repos/%s/pulls" % reg, {
        "title": "%s %s (%s)" % (e["id"], e["version"], e["part"]), "head": "%s:%s" % (me, branch), "base": base,
        "body": "Entry of `%s` %s from %s, release `%s`: %s, %d bytes, sha256 `%s`.%s" % (
            e["id"], e["version"], e["repository"], e["tag"], e["file"], e["size"], e["sha256"],
            " Signed (namespace %s)." % NAMESPACE if len(files) > 1 else " Unsigned.")})
    print("registry_publish: %s" % pr.get("html_url"))


def main(argv):
    if not argv or argv[0].startswith("-"):
        raise SystemExit(__doc__)
    tag, dry = argv[0], (argv[argv.index("--dry-run") + 1] if "--dry-run" in argv else None)
    with tempfile.TemporaryDirectory() as td:
        e = fetch(tag, os.path.join(td, "release"))
        out = dry or td
        os.makedirs(os.path.join(out, "cores"), exist_ok=True)
        entry = os.path.join(out, "cores", e["id"] + ".toml")
        with open(entry, "w") as f:
            f.write(registry_entry.toml(os.path.join(td, "release", "registry-entry.json")))
        files = [("cores/%s.toml" % e["id"], entry)]
        sig = sign(entry)
        if sig:
            files.append(("cores/%s.toml.sig" % e["id"], sig))
        if dry:
            print("registry_publish: dry run, %s written to %s; no pull request" % (", ".join(d for d, _ in files), dry))
            return 0
        pull_request(e, files)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
