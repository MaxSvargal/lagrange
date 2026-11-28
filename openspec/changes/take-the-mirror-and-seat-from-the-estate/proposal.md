## Why

`declare-the-estate-and-check-every-connection` gives one declaration of
hosts and repositories and a check that reports drift. Four of the seven
failures the analysis of 2026-11-20 traced stay possible after it, because
the gates and the loop still read their own copy of the fact:

- **Failure 5, a handback refused on GitHub's `main`.** `Gatehouse.Base.mirror/2`
  (`packages/gatehouse/lib/gatehouse/base.ex:134`) takes "the mirror" from
  the upstream of the local base branch (`upstream/2` at `:276`). RESHER's
  `main` tracks `origin` (GitHub), 667 commits behind the host mirror, so
  `testing/FR-1234` judged against GitHub and the handback was refused. The
  upstream is a per-checkout setting nobody chose for the gates.
- **Failure 4, a pass imported from the wrong seat.** The handback and
  `mix gatehouse.passed.import` read the pass from the path in
  `handback: [path:]`; a run on seat 2 wrote it elsewhere.
  `import-a-pass-from-its-seat-and-find-the-agent-cli` asks the host for the
  seat; it still takes the host and the path from `.gatehouse.exs`, and has
  no answer when the host's helper predates `--checkout`.
- **Failure 3, a consumer advisory that can never pass.** Lagrange's
  `./.gatehouse.exs:468` names `consumer_roots: ["../axonn-elixir",
  "../reelsberry", "../resher"]`. On the host and in the prepush seats none
  exists, so every run reports `not checked`. Lagrange, which is generic,
  names three products and, at `./.gatehouse.exs:234`, the host's address
  (`handback: [host: "dev1@130.17.17.61", ...]`).
- **Failure 7, a loop CLI that needs environment prefixes.** On the host
  `mix lagrange.loop status` works only as
  `MIX_ENV=... LAGRANGE_LOOP_HOST=... PATH=... mix lagrange.loop status`
  from the right directory as the loop owner. The units set that environment
  (`Lagrange.Loop.ServiceUnit`); an operator's SSH command does not, and
  gets another answer than the loop.

## What Changes

- **The gates' mirror is the estate's (`testing/FR-1234`, modified).** When
  the estate declares the repository and the checkout has its mirror remote
  (default `server`), the base of a recorded verdict is
  `MIRROR_REMOTE/BRANCH`, whatever the local branch tracks; the base line
  names `estate` as the source. Without an estate, or without that remote,
  the upstream is used as today and the base line says which and why.
- **A lane is cut from the same mirror (`verification/FR-1186`,
  modified).**
- **The handback's host and seats come from the estate
  (`testing/FR-1211`, modified).** The host is the estate's `prepush` host
  of the repository, the seat clones its `prepush` directory and seat count.
  `handback: [host:, path:, remote:]` stays an override; `handback: false`
  turns the host half off.
- **A pass import finds its seat (`testing/FR-1285`, modified).**
  `--from-prepush` takes an estate host name as well as an SSH target. The
  seat is the one `lagrange-prepush --checkout` names (`deployment/FR-385`);
  when the helper has no `--checkout`, the import reads each declared seat
  clone and takes the one whose ledger holds the commit's row.
- **The ahead item reads the estate's mirror (`coding-loop/FR-595`,
  modified)**, so a repository with no `handback:` section still gets it.
- **Consumer roots come from the estate (`verification/FR-058`,
  modified).** The consumers of a repository are the directories of the
  estate repositories that pin it. On a host, a consumer the estate does
  not put on that host is not reported at all. `consumer_roots:` stays the
  fallback without an estate.
- **`lagrange-loop REPO [ARGS]` on the host (`deployment/FR-466`).** One
  wrapper, installed by the converge, runs `mix lagrange.loop ARGS` in the
  repository's loop clone as the loop owner with the units' environment,
  read from one file per repository that the units read too. No args means
  `status`. `mix lagrange.platform check` gains a `cli:HOST` row.
- **Lagrange's `.gatehouse.exs` stops naming the host and the products.**
  `handback: [host:, path:]` and `openspec: [consumer_roots:]` are removed
  once the estate is converged and the orchestrator's pointer is set.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: modifies `testing/FR-1234` and `testing/FR-1211`.
- `verification`: modifies `verification/FR-1186`.
- `testing`: modifies `testing/FR-1285` (an approved change's requirement,
  not yet archived).
- `landing`: modifies `coding-loop/FR-595` (an approved change's
  requirement, not yet archived).
- `spec-process`: modifies `verification/FR-058`.
- `loop-host`: adds `deployment/FR-466`.

## Builds on and supersedes

| Item | State on 2026-11-20 | Relation |
|---|---|---|
| `declare-the-estate-and-check-every-connection` | draft | depends on: `Gatehouse.Estate` (`deployment/FR-491`, `FR-492`) and the `check` this change adds a row to |
| `import-a-pass-from-its-seat-and-find-the-agent-cli` (`deployment/FR-385`, `testing/FR-1285`, `coding-loop/FR-420`) | approved, 0/5 | folded in by amendment: its tasks stay and run first; this change modifies `testing/FR-1285` to take the host and the seats from the estate and to search the seats when `--checkout` is missing. `deployment/FR-385` and `coding-loop/FR-420` are unchanged and used as they are |
| `wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror` (`coding-loop/FR-595`, `FR-596`) | approved, 0/3 | folded in by amendment: its tasks stay and run first; this change modifies `coding-loop/FR-595` to read the mirror remote from the estate. `coding-loop/FR-596` is unchanged |
| `testing/FR-1234`, `testing/FR-1211`, `verification/FR-1186`, `verification/FR-058` | live | modified as above; behaviour without an estate is today's |
| `deployment/FR-263` (shared pass store of seat clones) | live | considered for the seat answer and rejected (design D3); the seats row of the estate check reads it |
| `Lagrange.Loop.ServiceUnit` | live | its `Environment=` lines move into the per-repository file the wrapper also reads |

The orchestrator may instead mark the two approved changes superseded by
this one and move their tasks here (design, Open questions 1).

## Non-Goals

- Removing `staging: [host:]` from `.gatehouse.exs` files (Lagrange's at
  line 184): the staging deploy reads it from a separate path; a
  later change moves it to the estate's `staging:` once
  `stage-a-main-whose-host-prepush-row-is-green` lands.
- The loop's follow of the mirror on the host (`coding-loop/FR-268`): the
  loop clone's upstream is the mirror by construction, unchanged.
- Adopting the estate in RESHER's `tools/gates/loop_lane.ex`: RESHER's
  task. Lagrange provides `mix lagrange.platform show --json`.
- Writing a pass to a shared store: design D3.
- The estate itself, its check and `connect`: the change this depends on.

## Metric

- Imports and handbacks that failed because of the seat or the base's
  source: 2 failed imports on 2026-11-14 (land/1114M, recorded in
  `import-a-pass-from-its-seat-and-find-the-agent-cli`) and 1 refused
  RESHER handback on 2026-11-20 (the wiring analysis, failure 5). Target:
  0 over the next 20 handbacks.
- `not checked` consumer advisories in a host run of
  `mix gatehouse.openspec.check`: 1 per run on 2026-11-20, naming
  `../axonn-elixir` and `../reelsberry`. Target: 0 on the host, and the
  same findings as today on a workstation with every consumer checked out.
- Host addresses and product names in Lagrange's tracked code and config
  (`address:` row of the estate check on Lagrange): 1 address and 3 product
  directories in `.gatehouse.exs` on 2026-11-20. Target: 0.
- Commands an operator types to read the loop's status on the host: one
  SSH line with three environment prefixes and a `cd` today. Target:
  `ssh dev-server lagrange-loop lagrange`.

## Impact

- `packages/gatehouse`: `Gatehouse.Base` reads the estate for the mirror;
  `Gatehouse.Handback.Host` and `Gatehouse.PassImport` read the host and the
  seats from it.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Consumers` derives
  consumer roots from the estate; `mix gatehouse.lane.new` cuts from the
  estate's mirror.
- `packages/lagrange_loop`: the ahead check of `coding-loop/FR-595` reads
  the estate's mirror remote; `Lagrange.Loop.ServiceUnit` writes
  `EnvironmentFile=`.
- `packages/lagrange_host`: the `loop_host` role installs
  `/usr/local/bin/lagrange-loop` and `/etc/lagrange/loop/<REPO>.env`;
  `LagrangeHost.Platform` gains the `cli:` row.
- Lagrange's `.gatehouse.exs`: `handback:` and `consumer_roots:` removed.

## Consumers

- RESHER: `tools/gates/loop_lane.ex` matches the mirror with its own regex
  and RESHER's `main` tracks GitHub; with this change its gates judge
  against the estate's mirror with no change to its `.gatehouse.exs`, and
  it gets the host handback without a `handback:` section.
  Cost: none in RESHER's files; one `mix lagrange.platform connect` on the
  workstation.
  Escape hatch: `handback: false`, or keep RESHER out of the estate.
- Axonn: `.gatehouse.exs` has no `handback:` section and its `main`
  tracks `origin` (the analysis, connection C2); with an estate entry its
  gates take the mirror from the estate and its loop gets
  `lagrange-loop axonn`.
  Cost: one estate entry.
  Escape hatch: no entry; behaviour as today.
- The host repository `dev-server-host`: one converge installs the wrapper
  and the environment files.
  Cost: one converge.
  Escape hatch: the units still run without the wrapper.
