## Context

The flakes listed in the proposal were reported by lanes rp-flows2,
rp-suites and the gatehouse lanes while several lanes ran on one machine.
`keep-the-package-suites-honest` fixed the ones its own lane met and wrote
the method: reproduce with the whole suite, find the cause, prove it with
a fault injection, never sleep or retry. This change applies that method
to the rest, and gives it a command so the next flake costs one line to
reproduce.

## Decisions

### D1. Load is busy OS processes, not a slower test

`mix gatehouse.flake` starts K x `System.schedulers_online()` ports
running a shell busy loop, linked to the task and killed in an `after`
block and by a port-close monitor, then runs `mix test <path> --seed <s>`
N times in the path's package with `MIX_DEPS_PATH` pointing at the root
`deps/`. Fresh seeds come from `:rand.uniform/1`. Alternatives: ExUnit's
`--repeat-until-failure` alone (rejected: no load, so it reproduces none
of these; it is still what each run uses inside one VM when N is large);
`stress-ng` (rejected: not on every machine).

### D2. A hypothesis is confirmed by a fault injection that fails in one run

For each flake the task writes the edit that makes the suspected race
certain (a delay at the suspected point, a forced out-of-process job,
a write to standard output from a neighbour), and records it with
`Fault-injection:` and `Caught-by:`. A hypothesis no injection confirms is
written down as refuted, with the run that refuted it.

### D3. Fixes wait on state, never on time

Allowed fixes: `assert_receive` on the message the code under test sends,
a wait on a state predicate, owning the resource (connection, cwd,
stdout) the test reads, or making the test's work smaller so it fits
its bound. Refused: a wider timeout, a retry, `Process.sleep/1`,
`async: false` without naming the shared state (as in
`keep-the-package-suites-honest` task 1.2).

### D4. A flake not fixed in one session is quarantined with its evidence

When a task reproduces the flake but cannot find the cause in one
session, it tags the test `@tag quarantine: "<owner> until <date>"` as
`gatehouse.quarantine --check` requires, writes the harness output and
the refuted hypotheses under the task, and leaves the task open. The
quarantine lane keeps running it, so it stays visible. When 20 runs at
`--load 2` on `main` pass and the task's injection or reading refutes
the hypothesis, the task is ticked with the `MEASURED` row and the
refutation, and the test stays in the gate; a later failure in the
flake-rate record reopens it as a new task (SCR-006).

### D5. The telemetry rule reads declarations, not product config

`Lagrange.Observability.Catalog.events/0` returns the framework's own
events without reading `:product`; the product's events come from the
product's own `telemetry_declared` module. The rule wraps each
`events/0` call and turns a raise into a finding (`testing/FR-1048/S1`),
and its moduledoc cites `testing/FR-1048` in place of `testing/FR-026`.
Alternative: always run the step under `MIX_ENV=test` (rejected: a
product's typed run in `:dev` would still crash on its own module).

### D6. Repeat counts

A fix is accepted at 20 runs with `--load 2` and no failure, recorded as
`MEASURED <date>` with the machine's scheduler count. The baseline
before the fix is the same command on `main`; when `main` passes 20 of
20 too, the injection of D2 is the only evidence and the task says so.

## Reuse record

- ExUnit `--seed` and `--repeat-until-failure`: used by the harness.
- `Gatehouse.Tests.Quarantine` and `mix gatehouse.quarantine --check`:
  D4's tags, unchanged.
- `keep-the-package-suites-honest` tasks 1.1 to 1.4: the method and the
  fixes already landed; not repeated.
- `Gatehouse.SourceRules.Telemetry.declared/2`: edited in place.
- Considered: `ExUnit.CaptureIO` with `capture_io(:stdio, ...)` for H8;
  the task decides once H8 is confirmed.

## Enforcement

`testing/FR-1047` and `FR-1048` are graded by the tests the contract
names. Each flake's fix is graded by its own test plus the recorded
harness run; the `test.quarantine` step keeps any quarantined test
visible on every run.

## Risks / Trade-offs

- **A machine with few cores reproduces less.** The harness scales load
  by schedulers, and the recorded count names them.
- **20 runs do not prove absence.** They bound the rate; the injection is
  the proof of cause.

## Open Questions

None.
