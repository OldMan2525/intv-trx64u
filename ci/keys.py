#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The bitstream key of a core (T279.1 P-5): 16 hex digits over the normalised content (ci/code_hash.py: comments and documentation drop
out) of every tracked file its gateware reads, as the git index of a commit holds them, and the build values of core.toml.

    python3 ci/keys.py <id> [--commit C]       print the entry <id>-<key>
    python3 ci/keys.py --all [--commit C]      print {"<id>": "<id>-<key>", ...} for trx64.toml [fork] cores
    python3 ci/keys.py specs <id>              print the pathspecs, one per line

The files: blocks/<b> for each block of core.toml `blocks`; cores/<id> without app/, sim/, logo/ and core.toml (overrides are in); the build
scripts tools/build_core.sh and tools/build_core.tcl. The text beside them: the part, trx64.toml vivado.image, core.toml's blocks, features,
defs, rtl and layer2_extra (a new version or name moves no key), and the stage path of each of the core's blocks (tools/sync_manifest.toml
[stage]; the rest of that file is the sync's and moves no key). The same content gives the same key in every
fork, so upstream's published entry of the example serves a fork that has not changed it. Needs the pinned code-hash libraries
(CODE_HASH_LIBS; the build image has them): without them there is no key.
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "tools"))
import trx64cfg  # noqa: E402

PART = "xc7a50tfgg484-1"
BUILD_FILES = ["tools/build_core.sh", "tools/build_core.tcl"]
CORE_KEYS = ["blocks", "features", "defs", "rtl", "layer2_extra"]


def specs(cid, core):
    s = ["blocks/%s" % b for b in core["blocks"]] + ["cores/%s" % cid] + BUILD_FILES
    s += [":(exclude)cores/%s/%s" % (cid, x) for x in ("app/**", "sim/**", "logo/**", "core.toml")]
    return s


def run(args, **kw):
    r = subprocess.run(args, cwd=ROOT, capture_output=True, **kw)
    if r.returncode != 0:
        raise SystemExit("keys: %s failed: %s" % (" ".join(args[:4]), (r.stderr or b"").decode(errors="replace").strip()))
    return r.stdout


def core_at(cid, commit):
    if not commit:
        return trx64cfg.core(cid)
    text = run(["git", "show", "%s:cores/%s/core.toml" % (commit, cid)]).decode()
    return trx64cfg.toml_loads(text, "cores/%s/core.toml@%s" % (cid, commit[:8]))


def stage_of(blocks, commit):
    if commit:
        text = run(["git", "show", "%s:tools/sync_manifest.toml" % commit]).decode()
        st = trx64cfg.toml_loads(text, "tools/sync_manifest.toml@%s" % commit[:8])["stage"]
    else:
        st = trx64cfg.toml_load(os.path.join(ROOT, "tools", "sync_manifest.toml"))["stage"]
    return {b: st.get(b, "") for b in blocks}


def entry(cid, commit=None, image=None):
    core = core_at(cid, commit)
    if image is None:
        image = trx64cfg.load(strict=True)[0]["vivado"]["image"]
    code_hash = [sys.executable, "-I", os.path.join(HERE, "code_hash.py")]
    run(code_hash + ["check"])
    env = dict(os.environ)
    with tempfile.TemporaryDirectory() as td:
        if commit:
            env["GIT_INDEX_FILE"] = os.path.join(td, "index")
            run(["git", "read-tree", commit], env=env)
        idx = run(["git", "ls-files", "-s", "--"] + specs(cid, core), env=env)
    if not idx.strip():
        raise SystemExit("keys: no tracked file of core %s" % cid)
    body = run(code_hash + ["index"], input=idx)
    build = {k: core.get(k, "") for k in CORE_KEYS}
    build["stage"] = stage_of(core["blocks"], commit)
    extra = "%s %s %s\n" % (PART, image, json.dumps(build, sort_keys=True))
    return "%s-%s" % (cid, hashlib.sha256(body + extra.encode()).hexdigest()[:16])


def main(argv):
    commit = None
    if "--commit" in argv:
        i = argv.index("--commit")
        commit = argv[i + 1]
        argv = argv[:i] + argv[i + 2:]
    if len(argv) == 2 and argv[0] == "specs":
        print("\n".join(specs(argv[1], trx64cfg.core(argv[1]))))
    elif argv == ["--all"]:
        cfg = trx64cfg.load(strict=True)[0]
        print(json.dumps({c: entry(c, commit, cfg["vivado"]["image"]) for c in cfg["fork"]["cores"]}, sort_keys=True))
    elif len(argv) == 1 and not argv[0].startswith("-"):
        print(entry(argv[0], commit))
    else:
        raise SystemExit(__doc__)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
