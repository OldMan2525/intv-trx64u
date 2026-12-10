# 0065. From 0.4.x every core is a large core; the host has no partition

Date: 2026-12-04

Status: Accepted (Alex, 2026-12-04, discussion #233); built under T284. Supersedes, for 0.4.x, [0055](0055-cores-load-through-icap-not-the-esp32.md)
(cores load through ICAP) and [0063](0063-pb-l1-grows-cores-that-do-not-fit-become-large.md) (the host block grows); amends
[0058](0058-full-bitstream-cores-by-iprog-from-a-flash-file.md) (IPROG from a flash file becomes the only way a core starts).

## Context

The line started with one host and a DFX partition: a core is a partial bitstream for `pb_l2`, loaded through the ICAP under
the running host and connected by the partition contract (`contract/`). Large cores (a full bitstream, started by IPROG) came
later for what did not fit. Measured cost of the partition:

- The host is routed with a reference core in `pb_l2`, and every host change rebuilds every DFX core. On 2026-12-04 the host
  did not route at 81.5 % of `pb_l1` (T283 D4, run 47308793658); the same design had routed on 2026-12-01.
- The floorplan splits the XC7A50T (`pb_l1` 19,400 LUT, `pb_l2` 12,000 after T283 D4); a core that does not fit becomes large
  anyway (0063).
- The contract fixes what a core can reach; a machine core that needs more needs a contract change and a host rebuild.

## Decision

Alex (#233): "As of 0.4.x the system will no longer support ICAP (DFX Partial loading) .cor and reject old .cor files that of
that kind." "So anyone out there building cores, you HAVE to move to large cores! The samples are trx64-ultimate and the
community ones already made by others."

- 0.3.x is the last line with the partition and partial cores.
- From 0.4.x the host is a full bitstream (the menu) without a partition; every core is a large core (`kind = "large"` `.cor`
  or `.cfw`), started by IPROG.
- The host refuses a partial `.cor` and says why.

## Consequences

- A host change no longer rebuilds a core; a core change no longer depends on the host's floorplan.
- Every core is a whole-device Vivado build of its own, with its own copies of the host blocks it needs (as the large cores
  have today).
- Every core start goes through the flash scratch file `/Flash/legacy/fullcore.bit` (`docs/c64u-flash-layout.md`): start time
  and flash writes per start are measured in T284 (S8).
- The seven DFX cores (vc20, atari800, apple2, coleco, defender, ti99, ddt_novic) become large or leave the release set
  (T284 Q1, Q2). The list of every place that changes is T284 §5.
