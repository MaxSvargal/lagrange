## Why

A test that fails alone on a gate seat and passes on the author's machine
is reported as `fails alone` with its failure text and nothing about the
host (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:820`). Finding which difference of the host caused it is an investigation by
hand each time.

## Evidence

- 2026-11-23, Axonn pin-bump prepush on host 217: six tests failed alone on
  the seat and passed on the Mac. One was the developer's `.env`
  (`LAGRANGE_SANDBOX_MECHANISMS`), others depend on the host in ways still
  being diagnosed; each took a separate investigation, and one went to a
  sub-agent.

## What Changes

- **A gate run records the environment it ran in (`testing/FR-1500`).** The
  OS and architecture, the scheduler count, the Elixir and OTP versions,
  the names (never the values) of the environment variables set, the
  executables the suite looks up that are on `PATH`, and whether Docker is
  rootless.
- **A test that fails alone names the differences.** When a recorded pass
  of the same test file exists from another machine, the `fails alone`
  report adds the fields that differ between that pass's record and this
  run's.

## Non-Goals

- No value of any variable is recorded or printed.
- No automatic rerun on another host.

## Capabilities

### New Capabilities

- `testing/FR-1500`: a test that fails alone names how its host differs.

## Impact

`packages/gatehouse` (the run record, the alone rerun report).
