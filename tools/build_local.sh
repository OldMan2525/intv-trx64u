#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Bitstream, app and .cor of one core on this machine, without GitHub (T279.1 S2): a Linux x86-64 host with docker and your own vivado-env image
# (vivado/build_image.sh). The last lines say WNS, the .cor's size and its SHA-256.
#
#   tools/build_local.sh <core id> [--image vivado-env:2024.1] [--bit <id.bit>]     (--bit: skip Vivado, pack this bitstream)
#
# 1. tools/build_core.sh <id> inside the vivado-env image (nice 15, the repository mounted at the same path)   -> build/<id>/out/<id>.bit
# 2. tools/pack_core.sh <id> inside the build image (ci/images.env)                                           -> build/<id>/<id>.cor
# Then publish the bitstream under its key so the pipeline (Vivado host none) finds it: python3 ci/bits.py publish <id> build/<id>/out
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
id="${1:?usage: tools/build_local.sh <core id> [--image IMAGE] [--bit FILE]}"; shift
image="$(python3 -I "$ROOT/tools/trx64cfg.py" get vivado.image)" bit=""
while [ $# -gt 0 ]; do
  case "$1" in
    --image) image="$2"; shift 2 ;;
    --bit) bit="$2"; shift 2 ;;
    *) echo "build_local: unknown option $1" >&2; exit 2 ;;
  esac
done
if [ -z "$bit" ]; then
  docker image inspect "$image" >/dev/null 2>&1 || { echo "build_local: no image $image here: build it with vivado/build_image.sh (docs/upstream/build-local.md)" >&2; exit 1; }
  docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$ROOT:$ROOT" -w "$ROOT" "$image" nice -n 15 timeout 4h tools/build_core.sh "$id"
  bit="$ROOT/build/$id/out/$id.bit"
fi
tools/pack_core.sh "$id" --bit "$bit"
