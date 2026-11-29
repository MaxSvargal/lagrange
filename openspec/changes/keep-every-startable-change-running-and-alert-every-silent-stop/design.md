## Context

Five silent stops on 130 on 2026-11-29 (proposal, Why). Each fix is the smallest rule that would have caught or cleared its stop, in the code that already reads that state.

## Evidence

Read on 130 on 2026-11-29 between 13:30Z and 14:20Z, from the loop database `lagrange_loop_dev1` in read-only transactions (tables `loops`, `task_runs`, `events`, `holds`) and the user journal of dev1. Times in UTC.

- `lagrange-loop-resher.service`: 48 `Scheduled restart job` lines from 11:19Z to 12:22Z, 4 of them by 11:58Z; the last error line `** (UndefinedFunctionError) function Resher.Extensions.Expr.CustomEq.name/0 is undefined (module Resher.Extensions.Expr.CustomEq is not available)`. No alert item opened.
- Loop `44e51be2` (RESHER `151-move-onto-lagrange-platform`): `crashed` at 12:28:51Z, outcome `failed`, owner `lagrange-loop-44e51be2`, locks `migration` and the `shape:` locks of its contract.
- Held streams (`holds`, target `stream:*`, last 48 h): Lagrange `gates`, `loop`, `runtime`, `coding-loop`, `testing`, `loop-host` (shares 0.4 to 0.6), all lifted by the orchestrator at 12:28Z to 12:29Z; RESHER `core` (0.9), lifted by a person. Over the last 7 days the old rule holds 6 streams; the rule of `coding-loop/FR-1944` holds 3 (Lagrange `runtime`, whose parks are coders' `blocked:` asks on tasks that belong to another tree, RESHER `core` and `220-rerun-only-unpassed-test-files-on-the-same-tree`).
- RESHER `08-add-notifications-and-integration-framework`: newest loops `3f708036` converged (2026-11-14), then `3de09ff2` started by hand at 13:22Z. `15-build-print-forms-engine`: newest loop `2db3f8fa` converged (2026-11-21); loop `8c6f3cf9` (2026-11-16, outcome waiting) still holds waiting runs of tasks 2.4, 3.4 and 4.1. The watch journal at 13:37Z lists every change waiting behind them and no line for either.
- Waiting runs: 188 Lagrange and 78 RESHER, all older than 30 min; 32 and 34 of them belong to a loop older than their change's newest code loop.
- Active turn hold `load:/home/dev1/loops/_loop/turns` (`waiting: load 40.5 over 16 cores`), 590 distinct minutes with a refresh today; 13 run units active, one with an agent process in its control group.

## Decisions

- D1 (`coding-loop/FR-1942`). The collector counts the user manager's `Scheduled restart job` lines of each `lagrange-loop-*.service` of a loop account in the last 15 min (`journalctl _UID=uid USER_UNIT=unit`) and the unit's last line naming an error (`_SYSTEMD_USER_UNIT=unit`); the pass raises over 3. The journal is the one record of restarts by time; `NRestarts` counts since the unit loaded.
- D2 (`coding-loop/FR-1942`). The watch runs `mix compile` in a child before each tick, once per tree of `HEAD`. The product's own ebin is on an uncached code path, so a child's build reaches the running watch with no restart. A red build holds the ticks until the tree moves: retrying an unchanged red tree each minute would load the host for nothing.
- D3 (`coding-loop/FR-1943`). A unit is matched to its loop by the eight hex digits of its name. An ended loop's unit gets `stale_after` to finish its own clean-up. A live loop is silent past `limit_wait`, the longest a turn waits before it runs, and its unit's control group holds only the VM's processes (`beam.smp`, `erl_child_setup`, `inet_gethost`, `epmd`); a turn waiting on the usage limit or the load hold is never silent by this rule. It runs only in the unit start mode, where the watch owns the run units.
- D4 (`coding-loop/FR-1944`). A park counts only when its run kind is `agent` or unset and its verdict carries no `environment`, `blocked_kind` or `hold` and is not the runner's `the base ...` or `the machine ...` ask. The parks the window leaves out also leave its size, so a window of machine parks holds nothing.
- D5 (`coding-loop/FR-1945`). Only a converged or waiting newest loop, which no other rule gave a line, is read. A change started at this base commit already waits for the next one; one with a waiting run waits on its ask. Starting from the loop's branch keeps a converged loop's commits.
- D6 (`coding-loop/FR-1946`). A superseded run is one whose loop is older than its change's newest code loop. A harness park's cause is gone while the host's load is under its cores and the disk floor check passes; the watch passes the load it reads, tests pass none.
- D7 (`coding-loop/FR-1947`, `deployment/FR-1686`). The check host's load comes through its lane gate's `load` verb, asked of the host and with the key `/etc/lagrange/mix.env` names, as the collector already asks for free seats (`coding-loop/FR-1920`). Agent sessions are `claude` processes in a loop or answer unit. The pass keeps one sample per pass in `idle-samples.tsv` and raises once the quiet samples span 15 min. Work is ordered by cause: live loops on a turn hold first, then each watch's ready changes (`Watch.startable/1`, recorded with the tick), open asks and queued lanes.

## Open Questions

- Should a coder's `blocked:` ask that names only the host (load, a missing machine) without a `blocked_kind` count as environment? Recommended: no, the prompt already asks for `blocked_kind`; a coder who skips it is the coder's park.

## Risks

- The restart count reads unit names alone: two accounts with a unit of one name share a count. Today only dev1 runs loop units.
- `mix compile` in the watch adds one compile per landing on 130 until builds move to the check host.
- The check host's gate account must accept the check-host key for the `load` verb; until it does the collector writes `unread-HOST.txt`.
