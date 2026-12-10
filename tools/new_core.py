#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Make a fork's own core from the example (T279.1 P-6, S1, S10).

    python3 tools/new_core.py <id> [--name "My Core"] [--four-cc MYCR] [--repo owner/name]

- copies cores/example/ to cores/<id>/ and renames it: layer2_example.v -> layer2_<id>.v (module layer2_<id>), core.toml (id, name, short),
  app/desc.toml ([core] id, name, title, folder, store), app/sdk.toml ([app] name), app/ue2emu.toml, the register block's ID parameter
  (the four characters, byte 0 first) and gateware.toml's identity;
- writes trx64.toml [fork] cores = ["<id>"] (cores/example stays: it is upstream's folder, a merge keeps it in step);
- renders README.md, BUILD.md, CONTRIBUTING.md, PROVENANCE.md and LICENSING.md from docs/upstream/templates/<name>.in with the core's
  name, id and repository (@CORE_ID@, @CORE_NAME@, @REPO@, @UPSTREAM@); ci/lint.sh fails on any @NAME@ left.
Refuses an id that exists. Commit the result and push: the pipeline builds <id>.cor (the bitstream key is new: docs/upstream/build-local.md).
"""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import trx64cfg  # noqa: E402

SEEDS = ["README.md", "BUILD.md", "CONTRIBUTING.md", "PROVENANCE.md", "LICENSING.md"]


def sub_file(path, pairs):
    t = open(path, encoding="utf-8").read()
    for old, new in pairs:
        if old not in t:
            raise SystemExit("new_core: %r not found in %s" % (old, os.path.relpath(path, ROOT)))
        t = t.replace(old, new)
    open(path, "w", encoding="utf-8").write(t)


def repo_name():
    r = subprocess.run(["git", "-C", ROOT, "remote", "get-url", "origin"], capture_output=True, text=True).stdout.strip()
    m = re.search(r"[:/]([^/:]+/[^/]+?)(\.git)?$", r)
    return m.group(1) if m else "owner/repository"


def main(argv):
    if not argv or argv[0].startswith("-"):
        raise SystemExit(__doc__)
    cid, name, four, repo = argv[0], None, None, None
    i = 1
    while i < len(argv):
        if argv[i] in ("--name", "--four-cc", "--repo") and i + 1 < len(argv):
            if argv[i] == "--name":
                name = argv[i + 1]
            elif argv[i] == "--four-cc":
                four = argv[i + 1]
            else:
                repo = argv[i + 1]
            i += 2
        else:
            raise SystemExit(__doc__)
    if not re.match(r"^[a-z][a-z0-9_]{1,23}$", cid) or cid == "example":
        raise SystemExit("new_core: %r is no new core id (a-z, 0-9, _, 2-24 characters, a letter first, not example)" % cid)
    name = name or cid.replace("_", " ").title()
    four = (four or re.sub(r"[^A-Z0-9]", "", cid.upper())[:4]).ljust(4, "X")
    if not re.match(r"^[A-Z0-9]{4}$", four):
        raise SystemExit("new_core: --four-cc wants four characters A-Z, 0-9")
    repo = repo or repo_name()
    src, dst = os.path.join(ROOT, "cores", "example"), os.path.join(ROOT, "cores", cid)
    if os.path.exists(dst):
        raise SystemExit("new_core: cores/%s exists" % cid)
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns("__pycache__", "override"))
    os.rename(os.path.join(dst, "layer2_example.v"), os.path.join(dst, "layer2_%s.v" % cid))
    idhex = "32'h" + "".join("%02X" % ord(c) for c in reversed(four))
    sub_file(os.path.join(dst, "layer2_%s.v" % cid), [("module layer2_example (", "module layer2_%s (" % cid),
                                                     ("ID(32'h504D5845)", "ID(%s)" % idhex), ('// ID "EXMP"', '// ID "%s"' % four)])
    sub_file(os.path.join(dst, "core.toml"), [('id           = "example"', 'id           = "%s"' % cid),
                                              ('name         = "Example"', 'name         = "%s"' % name),
                                              ('short        = "EXAMPLE"', 'short        = "%s"' % cid.upper()[:12])])
    sub_file(os.path.join(dst, "app", "desc.toml"), [('id = "EXMP"', 'id = "%s"' % four), ('name = "Example"', 'name = "%s"' % name),
                                                     ('title = "Example core"', 'title = "%s"' % name),
                                                     ('short_title = "EXAMPLE"', 'short_title = "%s"' % cid.upper()[:12]),
                                                     ('folder = "example"', 'folder = "%s"' % cid),
                                                     ('store = "Example Settings"', 'store = "%s Settings"' % name)])
    sub_file(os.path.join(dst, "app", "sdk.toml"), [('[app]\nname = "example"', '[app]\nname = "%s"' % cid)])
    sub_file(os.path.join(dst, "app", "gateware.toml"), [('id = "EXMP"', 'id = "%s"' % four)])
    sub_file(os.path.join(dst, "app", "ue2emu.toml"), [('name = "example"', 'name = "%s"' % cid), ('id = "EXMP"', 'id = "%s"' % four),
                                                       ('core = "Example"', 'core = "%s"' % name), ('id = "example"', 'id = "%s"' % cid),
                                                       ("/Usb0/cores/example.cor", "/Usb0/cores/%s.cor" % cid)])
    # trx64.toml: only the cores line changes
    tp = trx64cfg.path()
    t = open(tp).read()
    t2, n = re.subn(r'(?m)^cores\s*=\s*\[[^\]]*\]', 'cores = ["%s"]' % cid, t)
    if n != 1:
        raise SystemExit("new_core: trx64.toml has no one-line `cores = [...]` in [fork]")
    t2 = re.sub(r'(?m)^name\s*=\s*"TRX64U-MC-CoreExample"', 'name = "%s"' % repo.split("/")[-1], t2)
    open(tp, "w").write(t2)
    up = trx64cfg.toml_load(os.path.join(ROOT, "ci", "upstream.toml"))["upstream"]["repository"]
    tdir = os.path.join(ROOT, "docs", "upstream", "templates")
    for s in SEEDS:
        p = os.path.join(tdir, s + ".in")
        if not os.path.exists(p):
            raise SystemExit("new_core: no template %s" % os.path.relpath(p, ROOT))
        t = open(p, encoding="utf-8").read()
        for k, v in (("@CORE_ID@", cid), ("@CORE_NAME@", name), ("@REPO@", repo), ("@UPSTREAM@", up), ("@FOUR_CC@", four)):
            t = t.replace(k, v)
        open(os.path.join(ROOT, s), "w", encoding="utf-8").write(t)
    print("new_core: cores/%s (%s, ID %s), trx64.toml cores = [\"%s\"], %s rendered for %s" % (cid, name, four, cid, ", ".join(SEEDS), repo))
    print("next: python3 tools/layer2_ports.py check %s; git add cores/%s trx64.toml %s; commit; push" % (cid, cid, " ".join(SEEDS)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
