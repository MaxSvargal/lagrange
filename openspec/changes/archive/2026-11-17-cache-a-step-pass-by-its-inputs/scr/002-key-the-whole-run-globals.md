# SCR-002: the content key also covers `.gatehouse.exs` and the `tests:` globals

Status: accepted

Recommended: accept; amend the first sentence of `testing/FR-1186` as below.

## Trigger

Signature: spec contradicts an approved requirement
Criterion: `testing/FR-1186` against `verification/FR-1180/S2`
Iterations affected: 1 (task 1.2)
Cost to date on this criterion: $0.00

## Current text

`testing/FR-1186`: "a hash over the sorted relative paths and contents of
the tracked and untracked files its globs match, the step's name, its
`inputs` string (`nil` gives no key), and the build of its check."

## Why the loop cannot satisfy it

`verification/FR-1180/S2` runs every step whole after a change to
`mix.lock`, `config/**` or `.gatehouse.exs`. A key over the step's globs
alone holds across such a change, so the `lib` step of
`packages/gatehouse/test/gatehouse/gates_since_test.exs` ("a changed test
global or .gatehouse.exs runs every step whole") passed earlier on its key
and the test went red. For a real gate a `mix.lock` upgrade of the checker
would keep the old pass.

## Fault layer

Specs

## Proposed replacement

`testing/FR-1186`: "a hash over the sorted relative paths and contents of
the tracked and untracked files its globs match and of `.gatehouse.exs` and
the `tests:` globals, the step's name, its `inputs` string (`nil` gives no
key), and the build of its check."

The code already does this (`Gatehouse.Tests.Settings.whole?/2`, used by
`Gatehouse.StepKey.keys/3` and the since-ref scope), recorded as a decision
in design D1.

## Behavior change?

**NO**

The key only misses more often: no step is skipped that the current text
would run.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (none; no scenario changes)
- [x] specs/testing/spec.md `testing/FR-1186` first sentence
- [ ] tasks.md (none)

## Alternatives considered

- Leave the globals out and change FR-1180/S2: rejected, it would let a
  dependency or config change keep a stale pass.
- Give up the key when a global changed since the recorded pass: rejected,
  it needs the recorded tree per key; hashing the globals is the same rule in
  one line.

## Decision

By: orchestrator (standing permission 13)
Date: 2026-11-16
Rationale: Accepted as proposed. Hashing the globals keeps verification/FR-1180/S2; the key only misses more often.
