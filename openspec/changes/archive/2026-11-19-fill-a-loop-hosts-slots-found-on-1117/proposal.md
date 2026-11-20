## Why

On 2026-11-17 the owner ordered the loop host (dev1, 130.17.17.61) kept at
full use. At 09:21 MSK it was not: RESHER started nothing for hours while its
work waited on five causes, each traced to its first fault. The ones below are
platform gaps; the RESHER-side and operational fixes are recorded in the
orchestrator's decisions log of that day. The nightly run's extra step is at
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:501`.
The fixed implementation directories are at
`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:152`.

| # | Evidence (MEASURED 2026-11-17) | Gap | Where it lands |
|---|---|---|---|
| 1 | The nightly `lagrange-green-full.service` ran `lagrange-prepush resher main SHA --nightly` on `e12babfa`. `mix prepush` passed (3069 s, "pass recorded"), then `mix test.tiers` ended with `The task "test.tiers" could not be found`, exit 1. `7ae68a9f` failed the same way the night before. | `lagrange-prepush --nightly` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:501`) runs `mix test.tiers` in every product, though only Lagrange defines it, so every RESHER nightly is red on a green tree. | `deployment/FR-423` |
| 2 | Every precommit of RESHER changes 15 and 152 (contracts with `requires: [chrome]`) ended `cannot verify: requires:chrome - the environment does not provide the required chrome`, so their turns stalled with "the turn moved no line" and then overflowed the session spend. The host held the pinned Chrome for Testing in `~/.cache/ms-playwright/chromium-1248/` (it runs, `--version` 156.0.8078.4), but no `chromium` or `google-chrome` was on any PATH, and the pool user `dev2` had no browser cache at all. | `lagrange-browser` installs the pinned browsers but puts no browser command on the PATH that runs, gates and ChromicPDF read. | `deployment/FR-424` |
| 3 | Eight Lagrange change loops held all 8 slots of the shared loop database while RESHER's one startable change (91) waited on "the machine's limit of 8 loops at once" for hours. | `coding-loop/FR-012` counts one host-wide limit and gives each free slot to whichever watch ticks first; nothing shares it between the repositories of one loop database. `share-one-capacity-ledger-across-a-hosts-loops` (draft) owns a fair share of providers across separate loop databases and waits on a long chain; this host has one database. | `coding-loop/FR-522` |
| 4 | At 8 loops `vmstat` read 32% idle and 30 to 37% steal at load 30 on 16 vCPU. The turn admission (`coding-loop/FR-412`, halved while a proof runs by `FR-413`) placed the load hold 181 times in 12 hours, 171 minutes held, while a third of the CPU was idle: the load average counts threads that wait on the hypervisor. A host profile cannot set `load_per_core`. | The load bound reads a figure the hypervisor inflates, and the host that knows its steal cannot tune it. | `coding-loop/FR-523` |
| 5 | RESHER change 174 (speed up and stabilize tests) task 1.1 was refused for gaming: `test/gates/criterion_formatter_lanes_test.exs: an existing test changed while no file under lib/ or priv/ did`. RESHER keeps its gate code under `tools/`, which `verification/FR-1002` does not count as implementation. | The implementation directories of the rewrite check are fixed to `lib/`, `priv/` and `.githooks/`. | `verification/FR-1303` |

## What Changes

- **`deployment/FR-423`**: a `--nightly` run of `lagrange-prepush` runs
  `mix test.tiers` only when the product defines that task (`mix help
  test.tiers` exits 0 in the seat clone). Otherwise it runs `mix prepush`
  with every lane (as today) and its log and verdict row say `tiers: none
  defined`; the run's exit is that of `mix prepush`.
- **`deployment/FR-424`**: `lagrange-browser` links the pinned full chromium as
  `chromium` in the account's `~/.local/bin`, for the loop owner and every pool
  user that runs turns, and the loop and gate units carry that directory on
  their PATH. A link to a missing or non-runnable binary is a `failed:` line.
- **`coding-loop/FR-522`**: when several repositories share one loop database,
  the watch of a repository with startable work never waits on the machine's
  limit while that repository runs fewer loops than its share, the limit
  divided by the repositories with running or startable work (rounded down, at
  least 1). A slot over every share goes to the first watch that asks, as
  today. The limit line names the share and who holds the slots.
- **`coding-loop/FR-523`**: the load the admission of `coding-loop/FR-412` reads
  is the one-minute load times the share of CPU time not stolen by the
  hypervisor over the same minute, and a host profile may set `load_per_core`.
- **`verification/FR-1303`**: `source_rules: [integrity: [code: globs]]` in
  `.gatehouse.exs` names the implementation files of the rewrite check of
  `verification/FR-1002`; the default stays `lib/`, `priv/` and `.githooks/`,
  and the finding names the globs it read.

The apps touched are `lagrange_host` (rows 1 and 2), `lagrange_loop` (rows 3
and 4) and `gatehouse` (row 5). The change adds no resource module.

## Non-Goals

- Raising the host's limit: the host repo sets the account turns (12 on
  2026-11-17, `deployment/FR-375`).
- Priorities between repositories; `share-one-capacity-ledger-across-a-hosts-loops`
  keeps the weighted fair share across loop databases.
- Changing `park_ceiling` or any other breaker ceiling.

## Impact

Rows 1 and 2 change two `loop_host` role files (`lagrange-prepush`,
`lagrange-browser`) and the unit PATH template; a converge applies them. Rows 3
and 4 change the watch's start order and the admission reading, no data.
Row 5 adds one optional key.
