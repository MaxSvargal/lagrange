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

## Forward review

### Related changes

- `put-the-lane-gate-trees-on-the-reflink-volume`: its task 1.1 (one OS-keyed flag list) is met by `Gatehouse.Clone.copy/3`; its seats move and alert stay its own.
- `seed-each-lane-gate-seat-from-a-warm-build-of-main`: its seat copies can call the same helper.

### Options

Two-way door: `lagrange_loop_volume: false` turns the volume off; the helper keeps the same `cp` fallbacks the sites had.

### Load and time budget

One probe per root and process (two `cp` of a 6-byte file); a converge adds one probe. A clone of a lane's `_build` and `deps` writes metadata only, against 585.8 MB and 169.9 s MEASURED on ext4.

### Complexity

Constant per copy and per probe.

### Resource bounds

The probe writes one 6-byte file and its clone and removes both; the cache holds one entry per root and `cp` path.

### Recursion and re-entry

None: a copy calls `cp` at most twice; the role's probe and move rerun safely.

### Failure and degraded mode

A refused clone ends as a plain copy; a probe that cannot write says nothing; a probe failure in the role turns the volume on, whose move skips any piece in use.

### Security and tenancy

The probe file sits under the loop root with the caller's owner and mode; the volume keeps the owner and mode of `_loop`.

### Public interface

`Gatehouse.Clone.copy/3` and `full_copy/2` (tier public); `lagrange_loop_volume: auto`; the `probe` phase of `lagrange-loop-volume`; the doctor's `copies` line.

### Observability

`mix lagrange.loop doctor` prints `copies: warning: copies are full copies on FSTYPE (ROOT)`; the converge prints the probe and the `left:` pieces.

### Second and third step

`lagrange.upgrade` can use the helper once `gatehouse` is a required dependency of `lagrange_gen`; the starter scripts already pass `--reflink=auto`.
