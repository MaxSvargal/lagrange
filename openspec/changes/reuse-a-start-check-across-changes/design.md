## Context

See proposal.md, "Why", for the figures. This section reads them against
the code on `server/main` at `e7c093471`.

## Evidence

MEASURED 2026-11-18 on the dev1 loop host (16 cores), loop database
`gate_run` events and the gate logs of the day:

1. **RESHER tree `77c7698e`.** Five changes cut from the same `main`
   commit start on the same tree. Their `precommit` start checks are five
   `gate_run` events with the same `tree`, `base` and `env`, about 58
   minutes each (`duration_ms` 3516350), all red. The code says why the
   second to the fifth ran: `reused/3` of `Lagrange.Loop.Runner`
   (`loop/runner.ex:1474-1492`) filters `change == ^task.change`, so the red
   recorded by change A is invisible to change B.
2. **Lagrange tree `408b570a`.** Seven start checks on one tree for
   seven changes, all green. `recorded_red/1` (`loop/runner.ex:1494-1514`)
   matches only `red_agent` and `red_person`, so even the same change
   would have run its green again after a park.
3. **The change does not reach the gate.** `env/5` (`loop/runner.ex:3013-3025`)
   passes `GATEHOUSE_LANE`, `GATEHOUSE_CHANGE`, `GATEHOUSE_TASK`, the model
   and the effort. In `packages/` only `Gatehouse.Events.Context`
   (`events/context.ex:54`) reads them, to label events.
   `Gatehouse.Environment.fingerprint/1` drops all of them (`@per_run`,
   `gatehouse/environment.ex:141`). The gate's verdict on a tree, base and
   environment is the same for every change.
4. **The machine is implicit.** The key has no machine field. The
   fingerprint holds the architecture, PATH and PATH directory times,
   which almost always differ between machines, and the event read is
   scoped to one `repo_root`; two hosts sharing one loop database with
   the same checkout path could still match.

## Existing requirements this change extends

- `coding-loop/FR-526` (no gate again on a tree, base and environment
  that hold its red) and its design D4 (the fingerprint) and D5 (the
  lookup): FR-550 replaces D5's lookup by change with a lookup by
  repository and machine; FR-551 adds the green.
- `coding-loop/FR-033` S5 (no check again on the same tree inside one
  session's batch): unchanged; `last_check` is still read first.
- `coding-loop/FR-265` (one `gate_run` per run): one more field.
- `testing/FR-1113` (the commit gate skips a tree that passed) and
  `testing/FR-050` (quarantine of a flipping test): read, not changed.

## Goals / Non-Goals

**Goals:** a start check runs once per gate, tree, base, environment and
machine, whatever the change and whatever the colour.

**Non-Goals:** reuse after a turn for a green, reuse for the finish
gate, a new store.

## Decisions

### D1 - the loop database, not the verdict store of `record-one-verdict-per-tree`

`record-one-verdict-per-tree` (approved, no task ticked) records one row
per tree, settings fingerprint (`gates/FR-040`) and rung in
`gatehouse/verdicts.jsonl` (`gates/FR-048`), and the push hook reads it
(`gates/FR-049`). Reading that store here was the first choice, since it
would make one record of a verdict. It does not fit, for three reasons:

- **Its key is wider than this one.** A row holds no base commit and no
  runtime environment; that change names the runtime environment a
  non-goal. A loop start check judged against base B1 under PATH P1 must
  not stand for one against B2 or under P2 (RESHER's red before chromium
  was on PATH is that case). Adding `base` and `env` to the row would
  change the key the push hook reads, a platform decision of that change,
  not this one.
- **Its writer does not exist yet.** It depends on
  `give-every-repository-one-gate-ladder-and-lane-worker` and
  `admit-every-gate-run-through-one-seat`, and through them on two more
  changes, none started. The loop's `gate_run` event already records
  `tree`, `base`, `env`, `outcome` and the findings of a red
  (`coding-loop/FR-526`, on `main`), so this change is a filter and two
  fields.
- **A red needs its findings.** The reused red becomes the coder's first
  prompt. A verdict row keeps only the first finding of each step
  (`record-one-verdict-per-tree`, risk R4); the `gate_run` event keeps all.

So `.openspec.yaml` does not depend on it. When `gates/FR-048` lands, the
loop's gate runs write rows there too, through `mix gatehouse.run`; the
loop keeps reading its own stricter key, and the two never disagree on a
green because a loop key match implies a store key match on the same
settings.

### D2 - the key

`reused/3` filters `kind == "gate_run"` in the repository and matches
`gate`, `tree`, `base`, `env` and `host`. `host` is the host profile's
`name`, which defaults to the machine's host name
(`Lagrange.Loop.HostProfile`), recorded by `trace/5`. An event without `host` matches nothing, so the first run
after the upgrade records the field and the next one reuses. The verify
host guard of D5 (`Map.get(profile, :verify_host)`) stays first.

Alternative: put the host in the fingerprint. Rejected: the fingerprint
is a hash of what the gate depends on, and a reader of `check_reused`
should see the machine by name.

### D3 - why a green is now safe to reuse

D5 of `stop-spending-gates-on-reds-a-turn-cannot-move` left greens to
`testing/FR-1113` to keep that change about reds, not because a green
reuse is wrong. On the same tree, base, environment and machine a second
run is the same run: the inputs that decide a step are the same bytes
and the same tools. What can still differ is chance:

- **A flake.** A test that passed once and fails one run in ten is a
  defect of the test, quarantined with an owner and a date
  (`testing/FR-050`). Running the start check again to catch it spends
  58 minutes per change for one draw.
- **The finish gate still runs.** `finish_change/3` calls `graded/4`,
  which runs `st.check` and never reads the lookup; a change cannot land
  on a reused verdict. FR-551 S3 holds that.
- **A turn's check runs.** A green start check only lets the first coder
  turn begin. The check after the turn is never served by a green
  (FR-551 S2), so a turn that broke nothing on a tree another change
  proved green still gets its own run; reds after a turn keep FR-526 S2.

A reused red has the opposite risk, a hidden flake that stops a task;
FR-526's risk list already accepts it, and a stalled task's ask names
the log.

### D4 - `recorded/2` replaces `recorded_red/1`

`recorded/2` takes the event and the check's role (`:start` or `:turn`).
For `:start` it accepts `green` with exit 0 as a passed check with no
findings, and `red_agent` or `red_person` as today; for `:turn` only
the reds. `capped` and `harness` are never accepted. `reused!/4` adds
`"from" => event.change` to `check_reused`.

### Reuse record

- `Lagrange.Loop.Runner.reused/3`, `recorded_red/1`, `reused!/4`,
  `trace/5`: extended, not replaced.
- `Gatehouse.Environment.fingerprint/1`: reused unchanged.
- `Lagrange.Loop.HostProfile` `name`: the machine id.
- `Gatehouse.Verdicts` and `record-one-verdict-per-tree`'s rung rows:
  considered and not adopted (D1).
- `Gatehouse.CommitGate`'s tree skip (`testing/FR-1113`): not reused; it
  answers "did this tree pass the commit gate", not "what did this gate
  say on this base and machine".
- `Lagrange.Loop.Stalls` and the `red-unmoved` park of FR-526 S5: kept
  per task.

### Enforcement

The scenarios in `contract.yaml`, run by the `lagrange_loop` suite in
`prepush`. The scripted gate of `red_reuse_test.exs` counts its runs, so
a reuse that silently runs the gate fails the count.

## Risks / Trade-offs

- [Two changes need different checks on one tree] -> none known: the
  gate reads no change name (Evidence 3). If a product's gate ever reads
  `GATEHOUSE_CHANGE`, `@per_run` must drop it from that product's
  `per_run` list, and the fingerprint then separates them.
- [A flaky green is reused] -> one draw stands for several changes'
  start checks; each turn's check and the finish gate still run.
- [Two hosts share one loop database and one checkout path] -> `host`
  in the key, so a reuse never crosses machines.

## Migration Plan

No data migration. Old `gate_run` events lack `host` and are not reused.
Rollback is a revert; the extra field is ignored by older code.
