## Context

The loop volume role and its piece-by-piece move landed (`68a3aa9c0ea`, `cae9fe4a536`) but are off by default; the
copy sites each carry their own flags and none says when a copy is a full copy.

## Evidence

- `findmnt -T ~/loops/_loop` on 178: `/dev/sda1 ext4`; `findmnt -t xfs,btrfs`: nothing.
- `cp --reflink=always` of a 1-byte file in `/tmp` on 178: "Operation not supported", exit 1 (coreutils 9.4).
- The lane.new copy measured in the proposal's Evidence.

## Decisions

- **D1. One helper in `gatehouse`**, which `gatehouse_openspec` and `lagrange_loop` already depend on. The clone
  flag goes by OS, never by the probe, so a copy never waits on a probe.
- **D2. The probe is a warning in `Preflight.machine/2`** (`{:warning, reasons}`), so `doctor` prints it and
  `Preflight.run/2`, which refuses only on `:error`, starts the loop as before.
- **D3. `auto` probes in the role with the move script's new `probe` phase**, so the role, the doctor and the probe
  agree on one test (`cp --reflink=always`).

## Risks / Trade-offs

- [A converge on every ext4 loop host now makes the image] -> it is sparse and pieces move only while idle;
  `lagrange_loop_volume: false` opts out.
