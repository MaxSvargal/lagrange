## Why

On 2026-12-19 on gate@178 the RESHER watch ran with a hand systemd drop-in,
`60-resher-runtime.conf`, which set `LAGRANGE_PATH` to a copy of Lagrange
3bd1bf0846 and `MIX_BUILD_ROOT` to its build. From 02:14Z the RESHER
`mix.lock` pinned fba7798f39, but the watch kept running 3bd1bf0846. Its old
preflight refused every critical change (18, 19, 25, 34, 91, 188) for hours,
although main's code (`coding-loop/FR-10183`) makes that a notice. Even
after the cause was gone, the identical refusals kept backing off ("starts
it again at 05:26Z"). The orchestrator switched the runtime by hand
(`~/manual/rt-fba.sh`). See design.md, Evidence.

## What Changes

- A watch that runs a runtime copy switches it when its checkout's lock
  moves the `lagrange` pin. It writes a copy of the pinned commit beside the
  running one and a build root seeded from the running one by reflink. It
  compiles, points the unit's drop-in at both, reloads systemd, and
  restarts the watch through the existing exit 75. Loop units keep running.
  Copies older than the newest two are removed, and a failed step leaves the
  unit as it was, with the `pin:` item (`coding-loop/FR-10244`).
- `mix lagrange.loop status` and the orchestrator brief show the commit the
  watch runs beside the pin. One `runtime-lag` item asks the orchestrator
  while the two stay apart for over 30 minutes (`coding-loop/FR-10245`).
- The backoff of an identical refusal ends when the running code, the pin
  or the loop's settings change (`coding-loop/FR-10246`).

- Follow-up of the review of 2026-12-19 (`runtime-host.md`, D2 to D10,
  lane lgruntime-1219): the copy is a clone whose branches follow its
  origin, the pin bump builds in its own build root and retries a failed
  tag (`coding-loop/FR-10315`); the running commit is the compiled one, and a
  unit with the runtime drop-in gets its first copy (`coding-loop/FR-10316`);
  the drop-in is the own unit's, read back after the reload, and converge
  owns the `60-` drop-ins (`coding-loop/FR-10317`); a failed restart of the code
  follow is tried again (`coding-loop/FR-10318`); git calls are bounded, a
  failed switch leaves no copy, and a switch migrates first
  (`coding-loop/FR-10319`). `coding-loop/FR-10315` replaces the single try of
  `coding-loop/FR-653`; `coding-loop/FR-10316` replaces "the pin the first tick
  read" of `coding-loop/FR-1940/S3` with the compiled commit.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Runtime` (new), `Pin`, `Refusals`,
`Watch`, `Status` and `Orchestrator`. A watch without a runtime copy keeps
`mix deps.get` and its exit 75.
