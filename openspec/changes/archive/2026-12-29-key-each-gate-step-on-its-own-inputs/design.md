## Context

`Gatehouse.StepKey` (`testing/FR-1343`, unlanded) keys a step on its `paths:`
when it has them, on the base and scope when it has `scope:` or `plan:`, and
on the whole tree otherwise. The planner takes `plan` over `paths` over
`scope`, so a `paths:` on a scoped step would replace its planner: `paths:`
cannot be added to a step that already carries a `scope:`.

`boundary.packages`, `sobelow`, `quarantine` and `gate_answers` are scoped
steps; `task_ledger`, `prompt_names`, `dead_paths` and `text` are plain. Each
opens a known set of files, so each can name them.

`pubsub_check` calls `Mix.Task.run("loadconfig")`, which calls
`Application.put_all_env`, which makes a 5000 ms `GenServer.call` to
`:application_controller`. Under a Mac load of 60 that call can wait behind
the controller's other work and time out; the ledger text of the failures
names exactly this call. That the controller is slow, not blocked, is an
inference: task 1.3 reads the controller's queue in a failing run.

Task 1.3 could not read the queue in a real failing run. A coder turn may not
run the gate, and the loop host stood at a 5-minute load of about 10 on 16
CPUs, not the Mac's 60. It read it instead with a probe (2026-11-18): the
root project pushed in a plain `elixir` VM on 2 schedulers, `loadconfig` run
three times per case, and `Process.info(:application_controller,
:message_queue_len)` sampled every millisecond at high priority. With 0, 8,
64 and 512 busy processes beside it, `loadconfig` took 5 to 12, 10 to 15, 25
to 33 and 193 to 241 ms, and the queue never held more than 1 message. The
call's wait grows with the runnable processes it shares the schedulers with,
not with a backlog at the controller. So the 5000 ms timeout reads as a
starved VM, the case `gates/FR-033`'s rerun covers, and not as the
controller blocked behind other callers. A timeout itself was not
reproduced.

`Gatehouse.SourceCache` stores per-file scan results in a cache file named by
the module md5 and the checkout root, with entries keyed by absolute path. A
worktree that clones `_build` therefore finds no entry for its own paths, and
`Registries.Source.facts` parses every file in a cold process, which is the
peak. Cold against warm is the inference to measure in task 1.2.

## Goals / Non-Goals

**Goals:**
- A tick or a one-file edit reruns only the steps whose inputs it reaches.
- A step that declares nothing is visible and cannot be added silently.
- The two load failures stop costing a rerun.

**Non-Goals:**
- Those of the proposal.

## Decisions

**D1. `reads:` beside `paths:`, and `tree:` for the honest whole tree.**
`reads:` only narrows the key; the planner never sees it. `tree:` is a reason
string, so a reviewer reads why a step cannot be narrowed. A step with `tree:`
and `paths:` or `reads:` is a declaration error. Content globs enter the key
by blob id, path-only globs by path, so a step that only looks for a file
reruns when one appears and not when one is edited.

**D2. The check is a baseline, not a ban.** A new step must declare. The
steps this change leaves whole-tree sit in `ops/baselines/step_inputs.tsv`
with owner and end date, as every ratchet (`give-every-ratchet-an-owner-and-an-end`);
a row for a step that now declares is a failure, so the list only shrinks.
A project with no `step_inputs:` section is not asked, so no other consumer of
`gatehouse` changes.

**D3. A rerun in `raced/2`, not a longer timeout.** The call has no knob worth
raising: it is a default of `Application`. The step reruns once on an `:exit`
whose reason is a timeout of `GenServer.call` to `:application_controller`,
inside a `try`/`catch`, so a second end is the step's own. This is the shape
of the build-race rerun.

**D4. A portable scan keyed by content.** A scan declares `portable: true` only
when its result is a function of the bytes. Its entries live in a cache file
named by the module md5 alone, keyed by the content hash; every other scan
keeps the per-root file. The save drops entries no file holds, so the file
does not grow.

## Risks / Trade-offs

- A declaration that leaves out a file the check opens is a key miss, a green
  that should have been red. `testing/FR-1187` (the key-miss oracle) catches
  it; task 2.x runs it on each of the seven declarations.
- Portable entries are shared across checkouts, so a scan wrongly declared
  portable serves a stale result. Only the registries facts are declared.
- A larger `reads:` set costs a hash of more files per key; the one
  `git ls-tree` of `StepKey` already holds every blob id.

## Reuse record

`paths:` is reused for steps with no `scope:`; `Gatehouse.Gates.raced/2` is
extended, not copied; `Gatehouse.SourceCache` is extended with a second file
kind, not replaced; the baseline file shape is that of the other ratchets.

## Forward review

### Related changes

- `make-the-commit-the-gate` (depends on): owns `testing/FR-1343`,
  `testing/FR-1186` and design D2, which this change completes.
- `spend-the-prepush-on-what-changed` (composes): `testing/FR-1125` skips a
  project by its hash; a step-level key and a project-level skip stack.
- `run-the-read-only-gate-steps-beside-the-writers` (not changed): keeps
  `pubsub_check` and `registries` in the VM.
- `scan-the-repository-once-per-gate-run` (composes): one scan per run, while
  `gates/FR-034` makes the per-file facts survive a clone.
- `give-every-ratchet-an-owner-and-an-end` (reuses its baseline shape).
- `fix-seven-loop-and-lane-gaps-found-on-1116` (adjacent, not changed).
- `mix gatehouse.openspec.related` is absent on this base; the list comes
  from a grep of `openspec/changes/*/proposal.md`.

### Options

Two-way door: the two fields and the baseline are additive and cheap to remove, a project that declares nothing sees no change, and a stale cache entry only costs a rerun. Reuse is the default: `paths:` for plain steps, `raced/2` and `SourceCache` extended (Reuse record).

### Load and time budget

A tick-only commit today runs the eight steps: `boundary.packages` 87 s plus
`sobelow` and the rest, 73 to 228 s in all (MEASURED 2026-11-17). After this
change it runs `task_ledger` and `text`. The target is read from the "Commit
gate" tick row of task 4.1; no number is promised before it. The cost added is
one glob match per step per key, on the blob list already read.

### Complexity

Linear in the number of tracked files per step (a glob over the one
`git ls-tree` listing), about 6000 files today and 8 steps.

### Resource bounds

No process, file or connection is added. The portable cache is one file the
size of the registries facts of the tree, bounded by dropping unreferenced
entries at save. A crash leaves the previous cache file.

### Recursion and re-entry

The rerun of `gates/FR-033` is once: the second run's end is final, so the
gate cannot loop. A step key is computed before steps run and calls no hook.

### Failure and degraded mode

An unreadable portable cache is an empty cache: the scan parses every file.
A missing baseline file with a `step_inputs:` section is a `gates.check`
failure naming the file. A bad `reads:` glob fails the table check, not a run.

### Security and tenancy

n/a: no secret, tenant or trust boundary; the cache holds parse facts of
tracked files.

### Public interface

New: `reads:` and `tree:` on `Gatehouse.Step`, `step_inputs:` in
`.gatehouse.exs`, a `portable` flag on a scan. Compatible: a step that
declares none of them keys as before.

### Observability

The step summary prints `cached <key12>` (`testing/FR-1343`); the catch ledger
shows the share of cached runs per step. The alarm is `mix gates.check` on an
undeclared step, and a `pubsub_check` red in the ledger.

### Second and third step

The baseline lists the other undeclared steps; each later change removes
rows. At 10x the files, the key cost stays one pass over the listing.

### Grounding

`packages/gatehouse/lib/gatehouse/{step.ex,step_key.ex,planner.ex,gates.ex,table.ex,source_cache.ex}`,
`packages/gatehouse/lib/gatehouse/registries/source.ex`,
`packages/lagrange_resource/lib/mix/tasks/pubsub.check.ex`, `ops/lib/gates.ex`,
and the catch ledger columns timestamp, gate, step, status, seconds, tree, detail.
