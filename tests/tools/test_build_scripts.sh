#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The scripts of the local build, with fake vivado and docker on the PATH (T301, CoreExample issue 1). No Vivado, no docker, a few seconds.
#
#   tests/tools/test_build_scripts.sh
#
# Works in a git copy of the working tree (tracked and new files). Checks:
#   S1  build_core.sh: the directory of vivado's -log exists when vivado runs, and out/vivado.log is there after a failed build
#   S2  build_local.sh: `docker run --init` (before the image), and exit 124 of the build prints its own line and is passed on
#   S5  l2.sh runs the model with stage/host as its working directory
#   S6  tb_l2.cpp says its picture checks are the example's
#   S8  pack_core.sh: a relative --bit is passed to the container as an absolute path; --app-only without --bit reaches the container too
set -uo pipefail
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
fails=0
check() { if [ "$1" = 0 ]; then echo "ok   $2"; else echo "FAIL $2"; fails=$((fails + 1)); fi; }
w="$t/repo"; mkdir -p "$w" "$t/bin"
(cd "$SRC" && git ls-files --cached --others --exclude-standard -z | tar --null -T - -cf -) | (cd "$w" && tar xf -)
(cd "$w" && git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -q -m t)

# fake vivado: appends to the file of -log, as Vivado does, and fails when it cannot
cat > "$t/bin/vivado" <<'FAKE'
#!/bin/sh
while [ $# -gt 0 ]; do [ "$1" = -log ] && log="$2"; shift; done
echo "fake vivado in $PWD" >> "$log" || exit 3
exit 0
FAKE
# fake docker: `image inspect` succeeds, `run` records its arguments and exits with $FAKE_RC
cat > "$t/bin/docker" <<'FAKE'
#!/bin/sh
[ "$1" = image ] && exit 0
echo "$*" > "$FAKE_LOG"
exit "${FAKE_RC:-0}"
FAKE
chmod +x "$t/bin/vivado" "$t/bin/docker"

# S1
(cd "$w" && PATH="$t/bin:$PATH" HOME_VIVADO="$t/home" tools/build_core.sh example > "$t/s1.out" 2>&1); rc=$?
[ "$rc" = 1 ] && [ -s "$w/build/example/out/vivado.log" ] && grep -q "fake vivado in .*/stage/host" "$w/build/example/out/vivado.log"
check $? "S1 build_core.sh: vivado wrote its log (exit $rc, no bitstream), out/vivado.log exists"

# S2
(cd "$w" && PATH="$t/bin:$PATH" FAKE_LOG="$t/s2.args" FAKE_RC=124 tools/build_local.sh example > "$t/s2.out" 2>&1); rc=$?
[ "$rc" = 124 ] && grep -q "exit 124" "$t/s2.out"
check $? "S2 build_local.sh: exit 124 is said and passed on (exit $rc)"
grep -Eq '^run --rm --init ' "$t/s2.args" 2>/dev/null
check $? "S2 build_local.sh: docker run --init"

# S5, S6
grep -Eq 'cd "\$stage/host" && nice -n 15 "\$cache/obj/Vlayer2_\$id"' "$w/cores/example/sim/l2/l2.sh" \
  && grep -Eq 'cd "\$stage/host" && nice -n 15 "\$d/obj/Vlayer2_\$id"' "$w/cores/example/sim/l2/l2.sh"
check $? "S5 l2.sh runs the bench and the controls in stage/host"
grep -q "picture checks below .* are the example's" "$w/cores/example/sim/l2/tb_l2.cpp"
check $? "S6 tb_l2.cpp header: the picture checks are the example's"

# S8: a relative --bit, from a subdirectory. The PATH holds only what the docker branch needs and the fake docker, so the branch runs also where
# riscv32-unknown-elf-g++ is installed (the build image of the lint job, a Mac with the compiler)
s8="$t/s8bin"; mkdir -p "$s8"; ln -s "$t/bin/docker" "$s8/docker"
for c in bash dirname basename id; do ln -s "$(command -v "$c")" "$s8/$c"; done
mkdir -p "$w/build/example/out"; : > "$w/build/example/out/example.bit"
(cd "$w/build" && PATH="$s8" FAKE_LOG="$t/s8.args" ../tools/pack_core.sh example --bit example/out/example.bit > "$t/s8.out" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -q -- "--bit $w/build/example/out/example.bit" "$t/s8.args" && ! grep -q "must lie inside" "$t/s8.out"
check $? "S8 pack_core.sh: a relative --bit reaches the container as an absolute path (exit $rc)"
(cd "$w" && PATH="$s8" FAKE_LOG="$t/s8b.args" tools/pack_core.sh example --app-only > "$t/s8b.out" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -q -- "pack_core.sh example --app-only" "$t/s8b.args"
check $? "S8 pack_core.sh: --app-only without --bit reaches the container (exit $rc)"
[ "$fails" = 0 ] && echo "test_build_scripts: PASS" || { echo "test_build_scripts: $fails FAIL"; exit 1; }
