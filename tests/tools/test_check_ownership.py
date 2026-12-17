#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/check_ownership.py in fork mode compares against the merge-base with upstream's main, not against a tag (T321 P5, S7; audit A45).

    python3 -I tests/tools/test_check_ownership.py

Two git repositories in a temporary folder, each with this tree's tools/check_ownership.py, tools/trx64cfg.py and ci/upstream.toml: an upstream
with its release tag v0.1.0, and a fork cloned from it that changes an upstream path (tools/a.py) and a fork path, and releases its own v0.2.0,
a tag newer than upstream's. Upstream then moves on (ci/b.sh, v0.1.1). Checks:
  O1  the fork with the remote `upstream`: the base is the merge-base (upstream's v0.1.0 commit), tools/a.py is listed, ci/b.sh is not
  O2  after the fork merged upstream's main: the base is upstream's newest commit, ci/b.sh (upstream's change) is not counted as the fork's
  O3  no remote at all (a CI checkout): upstream's main is fetched from [upstream] url, the same base as O2
  O4  --strict is red for the upstream path the fork changed
  O5  a remote whose URL names trx64-mc/core-example-foo is not upstream's (its main is the fork's own): upstream's main is fetched as in O3;
      a remote whose URL names trx64-mc/core-example.git is upstream's
  O6  ci/lint.sh's ownership_warn turns O1's list into one warning (a GitHub annotation) and the list in the run's summary: shown, never red
  O7  upstream mode on a branch's first push (BASE_SHA all zeros) compares with upstream's main: a changed seed is red there, not first on main
  O8  a seed listed in ci/upstream.toml frozen is checked by its text at HEAD: another text is red, a push that only puts it back is green
The git configuration of the machine is left out (GIT_CONFIG_GLOBAL=/dev/null, GIT_CONFIG_NOSYSTEM=1): a url.insteadOf or a default branch
of the person running it changes nothing.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
fails = 0
ENV = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "GITHUB_")) and k != "BASE_SHA"}
ENV.update({"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t",
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"})


def check(ok, what):
    global fails
    print("%s %s" % ("ok  " if ok else "FAIL", what))
    if not ok:
        fails += 1


def git(cwd, *a):
    r = subprocess.run(["git", "-C", cwd] + list(a), capture_output=True, text=True, env=ENV)
    if r.returncode:
        raise SystemExit("git %s: %s" % (" ".join(a), r.stderr.strip()))
    return r.stdout.strip()


def put(repo, rel, text):
    p = os.path.join(repo, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(text)


def commit(repo, msg, tag=None):
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", msg)
    if tag:
        git(repo, "tag", tag)
    return git(repo, "rev-parse", "HEAD")


def own(repo, *a):
    r = subprocess.run([sys.executable, "-I", "tools/check_ownership.py", "--mode", "fork"] + list(a), cwd=repo, capture_output=True,
                       text=True, env=ENV)
    return r.returncode, r.stdout + r.stderr


def main():
    with tempfile.TemporaryDirectory() as td:
        up, fk = os.path.join(td, "upstream"), os.path.join(td, "fork")
        os.makedirs(up)
        git(up, "init", "-q", "-b", "main")
        for f in ("tools/check_ownership.py", "tools/trx64cfg.py"):
            put(up, f, open(os.path.join(ROOT, f)).read())
        t = open(os.path.join(ROOT, "ci", "upstream.toml")).read()
        t = re.sub(r"(?ms)^frozen = \[.*?^\]\n", "frozen = []\n", t)   # this tree's seeds are not in the test's repositories; O8 sets its own
        put(up, "ci/upstream.toml", t.replace("[upstream]\n", '[upstream]\nurl = "%s"\n' % up, 1))
        put(up, "tools/a.py", "a = 1\n")
        put(up, "ci/b.sh", "b=1\n")
        put(up, "trx64.toml", '[fork]\nname = "core-example"\ncores = ["example"]\n')
        put(up, "cores/example/core.toml", 'id = "example"\n')
        v010 = commit(up, "upstream 0.1.0", "v0.1.0")
        git(td, "clone", "-q", up, fk)
        git(fk, "remote", "rename", "origin", "upstream")
        put(fk, "tools/a.py", "a = 2   # the fork's change of an upstream path\n")
        put(fk, "cores/mycore/core.toml", 'id = "mycore"\n')
        put(fk, "trx64.toml", '[fork]\nname = "my-fork"\ncores = ["mycore"]\n')
        commit(fk, "the fork's first release", "v0.2.0")
        put(up, "ci/b.sh", "b=2\n")
        v011 = commit(up, "upstream 0.1.1", "v0.1.1")
        git(fk, "fetch", "-q", "upstream")

        rc, out = own(fk)
        check(rc == 0 and ("fork base %s, the merge-base with upstream/main" % v010[:12]) in out,
              "O1 the base is the merge-base with upstream/main (upstream's v0.1.0), not the fork's newer tag v0.2.0")
        check("upstream path changed by this fork: tools/a.py" in out and "ci/b.sh" not in out,
              "O1 tools/a.py (the fork's change) is listed, ci/b.sh (upstream's later change) is not")
        summary = os.path.join(td, "summary.md")
        fn = "".join(re.findall(r"(?ms)^warn\(\) .*?\n|^ownership_warn\(\) \{.*?^\}\n", open(os.path.join(ROOT, "ci", "lint.sh")).read()))
        r = subprocess.run(["bash", "-c", fn + 'ownership_warn "$1"', "_", out], capture_output=True, text=True,
                           env=dict(ENV, GITHUB_ACTIONS="true", GITHUB_STEP_SUMMARY=summary))
        check(r.returncode == 0 and "::warning::path ownership: 1 upstream path(s)" in r.stdout
              and "- upstream path changed by this fork: tools/a.py" in open(summary).read(),
              "O6 lint's ownership_warn: one annotation and the list in the run summary, exit 0")

        git(fk, "merge", "-q", "--no-edit", "upstream/main")
        rc, out = own(fk)
        check(rc == 0 and ("fork base %s" % v011[:12]) in out and "tools/a.py" in out and "ci/b.sh" not in out,
              "O2 after the merge of upstream's main: base upstream's newest commit, ci/b.sh not the fork's, tools/a.py still listed")

        git(fk, "remote", "remove", "upstream")
        rc, out = own(fk)
        check(rc == 0 and ("fork base %s, the merge-base with main of %s" % (v011[:12], up)) in out and "tools/a.py" in out,
              "O3 no remote: upstream's main fetched from [upstream] url gives the same base")

        rc, out = own(fk, "--strict")
        check(rc == 1 and "tools/a.py" in out, "O4 --strict is red for the upstream path the fork changed (exit %d)" % rc)

        foo = os.path.join(td, "gh", "trx64-mc", "core-example-foo.git")
        git(td, "clone", "-q", "--bare", fk, foo)
        git(fk, "remote", "add", "origin", foo)
        git(fk, "fetch", "-q", "origin")
        rc, out = own(fk)
        check(rc == 0 and ("fork base %s, the merge-base with main of %s" % (v011[:12], up)) in out and "tools/a.py" in out,
              "O5 the remote of trx64-mc/core-example-foo is not upstream's: upstream's main is fetched, tools/a.py still listed")
        mirror = os.path.join(td, "gh", "trx64-mc", "core-example.git")
        git(td, "clone", "-q", "--bare", up, mirror)
        git(fk, "remote", "add", "mirror", mirror)
        git(fk, "fetch", "-q", "mirror")
        rc, out = own(fk)
        check(rc == 0 and ("fork base %s, the merge-base with mirror/main" % v011[:12]) in out,
              "O5 the remote of trx64-mc/core-example.git is upstream's")
        shutil.rmtree(fk)

        zeros = dict(ENV, BASE_SHA="0" * 40)   # the first push of a branch: GitHub's `before` is all zeros
        def own_up(*a):
            r = subprocess.run([sys.executable, "-I", "tools/check_ownership.py", "--mode", "upstream"] + list(a), cwd=up, capture_output=True,
                               text=True, env=zeros)
            return r.returncode, r.stdout + r.stderr
        rc, out = own_up()
        check(rc == 0 and "0 paths changed" in out, "O7 upstream's main itself with no `before`: nothing changed, green (exit %d)" % rc)
        git(up, "checkout", "-q", "-b", "feat")
        put(up, "trx64.toml", '[fork]\nname = "core-example"\ncores = ["example"]\n# a changed seed\n')
        put(up, "tools/c.py", "c = 1\n")
        commit(up, "a branch that changes a seed")
        rc, out = own_up()
        check(rc == 1 and "RED upstream changed the fork path M trx64.toml" in out and "tools/c.py" not in out.split("RED", 1)[-1],
              "O7 a branch's first push (no `before`) that changes a seed is red against upstream's main (exit %d)" % rc)

        blob = git(up, "rev-parse", "main:trx64.toml")
        cfg = open(os.path.join(up, "ci", "upstream.toml")).read().replace("frozen = []\n", 'frozen = ["trx64.toml %s"]\n' % blob)
        put(up, "ci/upstream.toml", cfg)
        changed = commit(up, "the seed's frozen text")
        rc, out = own_up()
        check(rc == 1 and "RED upstream changed the fork path M trx64.toml" in out,
              "O8 a seed whose text is not the frozen one is red (exit %d)" % rc)
        git(up, "checkout", "-q", "main", "--", "trx64.toml")
        commit(up, "the seed put back")
        r = subprocess.run([sys.executable, "-I", "tools/check_ownership.py", "--mode", "upstream"], cwd=up, capture_output=True, text=True,
                           env=dict(ENV, BASE_SHA=changed))
        check(r.returncode == 0 and "RED" not in r.stdout + r.stderr,
              "O8 a push that only puts a seed back to its frozen text is green, though its diff changes the seed (exit %d)" % r.returncode)
    print("test_check_ownership: %s" % ("FAILED (%d)" % fails if fails else "ok"))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
