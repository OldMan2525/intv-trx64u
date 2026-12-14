#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The registry entry of one .cor (T279.1 P-7, S9; the entry form of MultiCore T239.4.1): what the pre-release carries beside the .cor as
registry-entry.json, and what tools/registry_publish.py turns into the registry's cores/<id>.toml.

    python3 tools/registry_entry.py write <id.cor> --repo OWNER/NAME --releases OWNER/NAME --tag TAG [--out FILE]
        the entry from the .cor's manifest (read by the pinned SDK's cor_pack.py, which checks the whole bundle) and trx64.toml [registry]
    python3 tools/registry_entry.py check <registry-entry.json> <id.cor>
        exit 1 unless SHA-256, size, id, version and IDCODE of the entry are the .cor's
    python3 tools/registry_entry.py toml <registry-entry.json>
        print the registry's cores/<id>.toml

The part comes from the manifest's idcode: 0362c093 (XC7A50T) is t50, 03631093 (XC7A100T) is t100; the version bits (the first hex digit)
do not count.
"""
import hashlib
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import trx64cfg  # noqa: E402

PARTS = {0x0362C093: "t50", 0x03631093: "t100"}


def cor_manifest(path):
    sdk = subprocess.run([sys.executable, "-I", os.path.join(HERE, "sdk_pin.py"), "--path"], capture_output=True, text=True).stdout.strip()
    if not sdk or not os.path.isfile(os.path.join(sdk, "tools", "cor_pack.py")):
        raise SystemExit("registry_entry: no SDK (python3 tools/sdk_pin.py --fetch)")
    sys.path.insert(0, os.path.join(sdk, "tools"))
    import cor_pack
    try:
        m, _ = cor_pack.parse(open(path, "rb").read())
    except cor_pack.CorError as e:
        raise SystemExit("registry_entry: %s: %s" % (path, e))
    return m


def part_of(idcode):
    p = PARTS.get(int(idcode, 16) & 0x0FFFFFFF)
    if not p:
        raise SystemExit("registry_entry: IDCODE %s is neither the XC7A50T nor the XC7A100T" % idcode)
    return p


def sha256(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def write(cor, repo, releases, tag, out):
    m = cor_manifest(cor)
    reg = trx64cfg.load(strict=True)[0]["registry"]
    # the SDK that was built (tools/sdk_pin.py --fetch writes .sdk/BUILT.json): the pin's, or a trial's of trx64.toml [sdk] release
    bp = os.path.join(ROOT, ".sdk", "BUILT.json")
    if not os.path.exists(bp):
        raise SystemExit("registry_entry: no .sdk/BUILT.json (python3 tools/sdk_pin.py --fetch)")
    built = json.load(open(bp))
    name = os.path.basename(cor)
    e = {"id": m["id"], "name": m["name"], "kind": "core", "state": reg["state"], "maintainer": reg["maintainer"], "repository": repo,
         "part": part_of(m["idcode"]), "version": m["version"], "tag": tag, "file": name,
         "url": "https://github.com/%s/releases/download/%s/%s" % (releases, tag, name), "size": os.path.getsize(cor),
         "sha256": sha256(cor), "idcode": m["idcode"].lower(), "base_api": built["base_api"]}
    if "contract" in m:
        e["contract"] = m["contract"]
    with open(out, "w") as f:
        json.dump(e, f, indent=2, sort_keys=True)
        f.write("\n")
    print("registry_entry: %s %s %s for %s, %d bytes, sha256 %s" % (e["id"], e["version"], e["part"], tag, e["size"], e["sha256"][:12]))
    return 0


def check(entry, cor):
    e = json.load(open(entry))
    m = cor_manifest(cor)
    bad = []
    for k, want in (("sha256", sha256(cor)), ("size", os.path.getsize(cor)), ("id", m["id"]), ("version", m["version"]),
                    ("idcode", m["idcode"].lower()), ("part", part_of(m["idcode"])), ("file", os.path.basename(cor))):
        if e.get(k) != want:
            bad.append("%s is %r, the .cor's is %r" % (k, e.get(k), want))
    for k in ("name", "kind", "state", "repository", "url", "tag"):
        if not e.get(k):
            bad.append("no %s" % k)
    if not e.get("url", "").endswith("/releases/download/%s/%s" % (e.get("tag"), e.get("file"))):
        bad.append("url %r is not the release asset of tag %s" % (e.get("url"), e.get("tag")))
    for b in bad:
        print("registry_entry: %s: %s" % (entry, b))
    if not bad:
        print("registry_entry: %s matches %s (%s %s, %d bytes)" % (entry, cor, e["id"], e["version"], e["size"]))
    return 1 if bad else 0


def q(s):
    return json.dumps(s)


def toml(entry):
    e = json.load(open(entry))
    lines = ["id = %s" % q(e["id"]), "name = %s" % q(e["name"]), "kind = %s" % q(e["kind"]), "state = %s" % q(e["state"]),
             "maintainer = %s" % q(e["maintainer"]), "repository = %s" % q(e["repository"]), "", "[%s]" % e["part"],
             "version = %s" % q(e["version"]), "url = %s" % q(e["url"]), "size = %d" % e["size"], "sha256 = %s" % q(e["sha256"]),
             "idcode = %s" % q(e["idcode"])]
    return "\n".join(lines) + "\n"


def opt(argv, name):
    return argv[argv.index(name) + 1] if name in argv and argv.index(name) + 1 < len(argv) else None


def main(argv):
    if len(argv) >= 2 and argv[0] == "write" and opt(argv, "--repo") and opt(argv, "--releases") and opt(argv, "--tag"):
        return write(argv[1], opt(argv, "--repo"), opt(argv, "--releases"), opt(argv, "--tag"),
                     opt(argv, "--out") or os.path.join(os.path.dirname(os.path.abspath(argv[1])), "registry-entry.json"))
    if len(argv) == 3 and argv[0] == "check":
        return check(argv[1], argv[2])
    if len(argv) == 2 and argv[0] == "toml":
        sys.stdout.write(toml(argv[1]))
        return 0
    raise SystemExit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
