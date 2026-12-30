#!/usr/bin/env bash
# The Intellivision core for MultiCore v0.4.0 / SDK 0.10.0 and both FPGAs, built in this clone (the core-example layout: no MultiCore tree is needed).
#   bash scripts/v0400.sh all      tree, app, build, pack (one Vivado run at a time: it refuses to start beside another)
#   bash scripts/v0400.sh tree     the pinned SDK, the stage of both FPGAs, and the check that the gateware is the released one's
#   bash scripts/v0400.sh app      the core's app from the published SDK 0.10.0 (the same for both FPGAs)
#   bash scripts/v0400.sh build    the XC7A100T's bitstream (Vivado, tools/build_part.py); the XC7A50T's is the tested one of the release below
#   bash scripts/v0400.sh pack     ~/trx64-artifacts/intv-<commit>.cor and intv_100T-<commit>.cor
# Every step stops with "STOP:" and the reason. Safe to run again: a finished bitstream of the same gateware is not built twice.
# The other cores of OldMan2525 share scripts/both.sh; it needs a MultiCore tree and its Vivado lane, which this core does not use. The checks are the same.
set -euo pipefail
ID=intv; REPO=intv-trx64u
W=$(cd "$(dirname "$0")/.." && pwd); OUT="$W/v0400_out"; ART=${ART:-$HOME/trx64-artifacts}; SDKDIR=${SDKDIR:-$HOME/trx64-sdk}
SDK=trx64-sdk-0.10.0.tar.gz; SHA=00426ecc3aa1c259f094d85282757e71230ff65f9a6aaa8e759c4bf8fe7e935b
REL50=v0.3.10; COM50=e93060cd; COR50=eb7e3551023f4f135b94d9227af56a982fa07d5a1ca043fc4fd9dcbe0b392f70; GW50=8f4e15adf80aa840
BIT100="$W/build/${ID}_100t/out/${ID}_100t.bit"; BIT50="$OUT/$ID.bit"
stop() { echo "STOP: $*"; exit 1; }
cd "$W"; mkdir -p "$OUT"
clean() { [ -z "$(git status --short)" ] || stop "$W has uncommitted changes (git -C $W status --short)"; }
# what the bitstream is made of: every staged file but papers, the logo, the descriptor and synth_check.tcl (a check run by hand); the descriptor's keys that Vivado gets; the Tcl
gateware_id() {
  bash tools/build_core.sh "$ID" --stage-only > "$OUT/stage.log" 2>&1 || { tail -5 "$OUT/stage.log" >&2; return 1; }
  { (cd "build/$ID/stage" && find . -type f ! -name '*.md' ! -name '*.pyc' ! -path './contract/*' ! -path "./cores/$ID/core.toml" ! -path "./cores/$ID/synth_check.tcl" ! -path "./cores/$ID/logo/*" | LC_ALL=C sort | xargs sha256sum)
    python3 -I - "$W/tools" "$ID" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import trx64cfg
c = trx64cfg.core(sys.argv[2]); print([(k, c.get(k)) for k in ("rtl", "features", "defs", "vhdl2008", "sv", "include_dirs", "data_files")])
PY
    sha256sum < tools/build_core.tcl; } | sha256sum | cut -c1-16
}
same_gateware() { local g; g=$(gateware_id) || stop "the stage of $ID"; [ "$g" = "$GW50" ] || stop "the gateware is not the one of release $REL50 ($g, not $GW50): the XC7A50T needs a Vivado run (tools/build_core.sh)"; }
sdk() {
  mkdir -p "$SDKDIR" .sdk
  [ -s "$SDKDIR/$SDK" ] || curl -fsSL -o "$SDKDIR/$SDK" "https://github.com/trx64-mc/sdk-foundation/releases/download/sdk-0.10.0/$SDK" || stop "download of $SDK"
  echo "$SHA  $SDKDIR/$SDK" | sha256sum -c --quiet || stop "the SDK file is not sdk-0.10.0's (delete $SDKDIR/$SDK)"
  grep -qx "sdk_tarball_sha256=$SHA" sdk.pin || stop "sdk.pin does not name SDK 0.10.0"
  cp "$SDKDIR/$SDK" ".sdk/$SDK"; python3 -I tools/sdk_pin.py --fetch > "$OUT/sdk.log" 2>&1 || { tail -5 "$OUT/sdk.log"; stop "tools/sdk_pin.py --fetch"; }
}
tree() {
  clean; sdk
  [ "$(git hash-object host/bootrom_pkg.vhd)" = 886c4cff075681ba3df1a55db1cf78de51772815 ] || stop "wrong boot ROM in host/"
  [ "$(python3 -I tools/trx64cfg.py targets "$ID" | xargs)" = "$ID ${ID}_100t" ] || stop "cores/$ID/core.toml does not name both FPGAs (parts)"
  same_gateware
  # stage-only leaves a bitstream in build/intv_100t/out alone
  python3 -I tools/build_part.py "${ID}_100t" --stage-only > "$OUT/stage100.log" 2>&1 || { tail -5 "$OUT/stage100.log"; stop "tools/build_part.py --stage-only"; }
  echo "tree: OK $(git log --oneline -1)"
}
app() {
  clean; sdk; rm -f "$OUT/app.ok"
  bash tools/pack_core.sh "$ID" --app-only > "$OUT/link.log" 2>&1 || { tail -20 "$OUT/link.log"; stop "the app does not link"; }
  grep '^pack_core: app' "$OUT/link.log" || stop "no app after the link"
  git rev-parse HEAD > "$OUT/app.ok"
}
bit100() {
  local dps b log="$OUT/${ID}_100t.log"
  if [ -s "$BIT100" ] && [ "$(cat "$OUT/${ID}_100t.ok" 2>/dev/null)" = "$GW50 $(sha256sum < "$BIT100" | cut -d' ' -f1)" ]; then echo "build ${ID}_100t: the finished bitstream of this gateware"; return; fi
  dps=$(docker ps --format '{{.Image}}') || stop "docker ps failed: cannot tell whether another Vivado run is on"
  ! grep -q vivado <<<"$dps" || stop "another Vivado run is on (docker ps): wait for it, then: bash $W/scripts/v0400.sh build, then pack"
  rm -f "$OUT/${ID}_100t.ok" "$BIT100"
  echo "build ${ID}_100t: started $(date +%H:%M), log $log"
  docker run --rm --init --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$W:$W" -w "$W" vivado-env:2024.1 nice -n 15 timeout 4h python3 -I tools/build_part.py "${ID}_100t" > "$log" 2>&1 || b=$?
  grep -E '^WNS |^=== (impl|kept|post-route)|^build_part: .*(timing failed|no bitstream|constraints|Vivado exited|no vivado|50T only|must be in)' "$log" | cut -c1-170 | tail -8 || true
  [ -z "${b:-}" ] || { [ "$b" != 124 ] || echo "timeout after 4 hours"; stop "no good bitstream for ${ID}_100t (exit $b): keep $log"; }
  if grep -nE 'CRITICAL WARNING.*(Synth 8-4445|Synth 8-2898|Designutils 20-1307|could not open|cannot open|not a valid site)' "$log" | head -5 | grep .; then stop "Vivado skipped a file or a constraint"; fi
  [ -s "$BIT100" ] || stop "no bitstream $BIT100"
  echo "$GW50 $(sha256sum < "$BIT100" | cut -d' ' -f1)" > "$OUT/${ID}_100t.ok"
  echo "build ${ID}_100t: OK"
}
# the XC7A50T's tested bitstream out of the released .cor (record 5 is the .bit file as it is)
bit50() {
  local c="$OUT/$ID-$REL50.cor" s; rm -f "$BIT50"
  [ -s "$c" ] || curl -fsSL -o "$c" "https://github.com/OldMan2525/$REPO/releases/download/$REL50/$ID.cor" || stop "download of $ID.cor $REL50"
  echo "$COR50  $c" | sha256sum -c --quiet || stop "$c is not the released file (delete it)"
  s=$(python3 -I tools/sdk_pin.py --path) || stop "no SDK: run tree first"
  python3 -I - "$s/tools" "$c" "$BIT50" "$ID" "$COM50" <<'PY' || stop "no bitstream in the released .cor"
import hashlib, sys
sys.path.insert(0, sys.argv[1]); import cor_pack
m, recs = cor_pack.parse(open(sys.argv[2], "rb").read())[:2]
bit = bytes(recs[5]); assert m["id"] == sys.argv[4] and m["bit_commit"] == sys.argv[5] and hashlib.sha256(bit).hexdigest() == m["bit_sha256"] and m["idcode"] == "0362c093"
open(sys.argv[3], "wb").write(bit); print("XC7A50T: the tested bitstream of", m["version"], m["bit_sha256"][:16])
PY
  echo "$GW50 $(sha256sum < "$BIT50" | cut -d' ' -f1)" > "$OUT/$ID.ok"
}
build() { clean; same_gateware; bit100; bit50; }
pack_one() {   # <name for the messages> <bit> <bit commit> <part> <file name>
  [ -s "$2" ] && [ "$(cat "$OUT/$1.ok" 2>/dev/null)" = "$GW50 $(sha256sum < "$2" | cut -d' ' -f1)" ] || stop "no bitstream for $1: run build first"
  [ "$(python3 -I tools/trx64cfg.py part-of "$2")" = "$4" ] || stop "the bitstream of $1 is for the other FPGA"
  bash tools/pack_core.sh "$ID" --bit "$2" --bit-commit "$3" --out "$OUT/$5" > "$OUT/pack-$1.log" 2>&1 || { tail -20 "$OUT/pack-$1.log"; stop "the packer stopped ($1)"; }
}
pack() {
  clean; same_gateware; mkdir -p "$ART"; local C f; C=$(git rev-parse --short=8 HEAD)
  [ "$(cat "$OUT/app.ok" 2>/dev/null)" = "$(git rev-parse HEAD)" ] || stop "no app of this commit: run app first"
  pack_one "${ID}_100t" "$BIT100" "$C" t100 "${ID}_100T.cor"
  pack_one "$ID" "$BIT50" "$COM50" t50 "$ID.cor"
  python3 -I tools/trx64cfg.py same-app "$OUT/$ID.cor" "$OUT/${ID}_100T.cor" || stop "the two files do not hold the same app"
  for f in "${ID}_100T" "$ID"; do cp "$OUT/$f.cor" "$ART/$f-$C.cor"; ls -l "$ART/$f-$C.cor" | awk '{print $5, $9}'; sha256sum "$ART/$f-$C.cor"; done
  echo "pack: OK ($ID, both FPGAs)"
}
case "${1:-}" in tree|app|build|pack) "$1" ;; all) tree; app; build; pack ;; *) echo "usage: v0400.sh all | tree | app | build | pack"; exit 2 ;; esac
