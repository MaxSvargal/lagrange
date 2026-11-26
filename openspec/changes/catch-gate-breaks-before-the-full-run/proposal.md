## Why

Operator (2026-11-26): approved all three ('Ок делай'; cancel: 'if it is not on the platform yet, add it').

A day of avoidable `prepush` restarts in Axonn (217) came from three gaps:

1. Two Axonn tests loaded `openspec/changes/<change>/contract/support/x.exs`
   with `Code.require_file(..., __DIR__)`. Archiving the change moved the
   directory and the tests died with `Code.LoadError` only in the full run.
2. `Gatehouse.SourceRules.TestIntegrity`
   (`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:80`) checks per path. A commit that split
   one long test file in two with every `test` header moved (assertions
   reworded in passing), and a commit that deleted a duplicate test whose
   scenario another test still proves, were both refused as weakened tests,
   so a person had to commit them.
3. Nothing cancels a running gate on a check host: the operator lists and
   stops `lagrange-lane-gate*` and `gatehouse-heavy*` user units by hand.

## Evidence

Reported by the operator on 2026-11-26 from Axonn's prepush runs: 217 avoidable restarts in one day, from the two `Code.LoadError` tests, two commits refused by `test_integrity` that a person then committed, and gates stopped by hand. Not re-measured here.

## What Changes

- **A test or support file loads no path of a change that will move**
  (`verification/FR-1428`). `mix gatehouse.openspec.archive_ready CHANGE`
  refuses while a test or support file outside the change's directory loads a
  path under `openspec/changes/CHANGE/` (a line with `__DIR__` or `../` before
  it), naming each `file:line` and the move to `test/support`.
  `mix openspec.check` reports the same reference to a change that is
  archived or missing (`Gatehouse.OpenSpec.ChangePathRefs`).
- **`test_integrity` reads the whole diff for what moved or what another test
  still holds** (`verification/FR-1427`). A `test "name"` header removed from
  one file and added to another takes its assertions with it: the removed
  assertion lines of the first that no identical added line paid are paid by
  as many added lines of the second. A deleted test file whose every
  `@tag subject:` or `@tag scenario:` key another test file holds after the
  diff is accepted, and the step names that file. Everything else is refused
  as before.
- **`lagrange-lane-gate REPO cancel`** (`deployment/FR-1499`) ends every gate
  of REPO running on the host: the entry of each held seat ends its client with
  "lane-gate: cancelled" and exit 130, the heavy tickets its log names as
  queued are cancelled, each `lagrange-lane-gate-REPO-N` and `gatehouse-heavy-ID`
  unit stopped is printed, and with nothing running it prints "lane-gate: nothing
  to cancel" and exits 0. `mix gatehouse.run --cancel` is skipped: no mix entry
  drives a remote gate by a repository name alone, and a wrapper would be more
  than one line.

## Capabilities

### Modified Capabilities

- `verification`: `FR-1427`, `FR-1428`.
- `deployment`: `FR-1499`.

## Impact

- `packages/gatehouse`: `Gatehouse.SourceRules.TestIntegrity`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.ChangePathRefs`, `Gatehouse.OpenSpec.ArchiveReady`, `Gatehouse.OpenSpec.checks/0`.
- `packages/lagrange_host`: the `loop_host` role's `lagrange-lane-gate`.
- `ops`: the `change path ref` step of `Ops.Gates`.

Risk: `test_integrity` now lets through a whole test moved with its header and
reworded assertions, and a deleted test file whose scenario keys are held
elsewhere. A moved test that also drops an assertion is paid by another moved
test's surplus in the same file pair.
