## Context

See proposal.md - Why. A hotfix lands before its checks
(`coding-loop/FR-1621`) or after a cheap one (`deployment/FR-1683`); a
red opens a fix-forward item for the orchestrator. The reactor of
`act-on-every-red-verdict-at-once` classifies stream rows and starts fix
lanes; `start-a-repair-run-on-a-red-main` defines a bounded repair for a
red `main`.

## Best practices applied

- **Classify a failure before acting on it.** A failure that does not
  reproduce in isolation is an environment fault; spending an agent on it
  wastes turns and invites a "fix" that loosens a test. A failure that
  reproduces alone is deterministic and has an oracle.
- **The failing test is the oracle, so the fix may not edit it.** A repair
  that changes its own oracle proves nothing (the test-integrity rule of
  every repair-bot design: SapFix and Getafix land code-side fixes and
  keep the failing test fixed).
- **Mutation testing as a proof the fix is tested.** A patch whose
  mutants survive is not pinned by any test; requiring the touched lines'
  mutants to die is the cheap, local form of that proof.
- **Bound every automatic retry.** One requeue for overload, two repair
  sessions per hotfix; then a person.

## Evidence

- From the orchestrator's brief of 2026-12-01, quoting
  `~/orch/trainq/events.log` on dev2 (not read directly): the four red
  rows and times in proposal Why; the overload text `too_many_connections`
  and "could not create the loop's database: killed"; checks started at
  17:16:23Z and 17:16:24Z.
- `git show --stat 016cd9acc1`: one file,
  `packages/lagrange_loop/test/lagrange/loop/pinned_inputs_test.exs`, 15
  deletions (`defp change(lib)`, `defp repo(dir, lib)`), committed
  2026-11-30T17:13:46Z, subject "Drop the helpers the removed rehearsal
  tests left unused".
- `git show --stat 741a87bd08`: five `.golden` files under
  `packages/lagrange_ai/test/golden/` and
  `packages/lagrange_payments/test/golden/`, one line each, committed
  17:46:06Z.
- `packages/lagrange_loop/lib/lagrange/loop/verdict_class.ex:11-13`:
  `load` only when every failed step failed by timeouts at high load.
- `packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex:146-154`: a
  `code` row opens one item and starts one fix lane per key.
- `packages/gatehouse/lib/gatehouse/tests/lanes.ex:854`: the suites step
  prints `fails alone: <tests>`; `:860` prints `passes alone: <tests>`.
- `packages/lagrange_loop/lib/lagrange/loop/db_wait.ex:2-9`: the loop's
  commands already treat the connection limit as a wait, not a fault.
- `packages/gatehouse/lib/mix/tasks/gatehouse.mutate.ex`:
  `mix gatehouse.mutate [--base REF]` mutates the clauses a diff touches
  and runs the tests that cover each mutant.

## Decisions

### D1. Hotfix rows only

The `overload` class applies to rows whose gate is `hotfix` (the check of
`deployment/FR-1683` or the prove of `coding-loop/FR-1621`). Changing
`coding-loop/FR-354` for every gate would change approved behaviour; a
hotfix is the case where a person is otherwise paged.

### D2. Reading the tests

The class reads the report's `fails alone:` and `passes alone:` lines and
its failures (`gates/FR-020`). The connection-limit text is matched on
`too_many_connections` (SQLSTATE 53300) and the loop's "could not create
the loop's database". A compile step's findings with a file and line count
as an oracle; they are deterministic as a test that fails alone is.

### D3. The session

It is the reactor's fix lane with a repair brief: the oracle list, the
log path, the forbidden paths and the hand-back command. Its key is
`repair:hotfix:<name>:<tree>`, as `start-a-repair-run-on-a-red-main` D4
keys a head. The hand-back check reads `git diff --name-only <red tree>`
and, for each test file, that every removed line belongs to a definition
the log names unused and no other line changed.

### D4. Mutation before requeue

The repair's hand-back runs `mix gatehouse.mutate --base <red tree>`
through the heavy-run queue on the check host, with `--file` for each
oracle test's package. A survivor returns to the session as its next turn
input; the attempt bound counts sessions, not turns.

### Reuse record

- `Lagrange.Loop.VerdictClass`, `Lagrange.Loop.VerdictReact`: extended.
- `Gatehouse.Mutation` (`mix gatehouse.mutate --base`): reused unchanged.
- The `fails alone` lines of `Gatehouse.Tests.Lanes`: reused as the
  oracle source.
- The repair key and attempt bound of `start-a-repair-run-on-a-red-main`:
  reused by shape.
- `mix gatehouse.golden.record` of `testing/FR-1640`: the only golden
  writer a repair may use.

## Risks / Trade-offs

- [Overload hides a real red] -> one requeue only; the second red of the
  same tree is `code`. A test that failed alone is never overload.
- [The session deletes a used helper] -> only definitions the log names
  unused, and the compile with `--warnings-as-errors` must pass.
- [Mutation is slow] -> it runs only the touched clauses and the tests
  covering them, through the heavy-run queue; MEASURED cost is task 3.1's
  deliverable.
- [A real red with no oracle] -> no session; the item stays for the
  orchestrator.

## Forward review

### Related changes

`mix gatehouse.openspec.related "hotfix red repair session overload fails alone mutation"`:
the changes in the proposal's Overlap.

### Options

Two-way door: a class and a session type behind the reactor's policy;
turning the policy off leaves the fix-forward item alone.

### Load and time budget

An overload requeue is one hotfix check (the same cost as the first). A
repair is one session plus one mutation run of a few clauses.

### Complexity

Constant per row; the hand-back check is linear in the diff.

### Resource bounds

One requeue per tree; two sessions per hotfix name; one session per key.

### Recursion and re-entry

A requeued check's red is a new row of the same tree and is `code`; a
repair branch is a new hotfix whose own red follows the same rules under
a new name.

### Failure and degraded mode

A session that cannot start leaves the row unacted, as
`coding-loop/FR-355` does; the item stays.

### Security and tenancy

The session runs with the fix lane's rights; it cannot write protected
paths (the hand-back check refuses them as well).

### Public interface

The `overload` class in the stream's `classified` rows; the
`repair:hotfix:` key in the inbox.

### Observability

`classified` rows name the evidence; the fix-forward item names each
session and its result.

### Second and third step

`start-a-repair-run-on-a-red-main` can take the oracle rule and the
mutation step for main repairs.
