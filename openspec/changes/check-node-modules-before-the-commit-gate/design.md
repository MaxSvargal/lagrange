## Context

`Gatehouse.CommitGate.run/3` (`packages/gatehouse/lib/gatehouse/commit_gate.ex:30-52`) reuses a recorded verdict on the staged tree or judges it. `Gatehouse.Handback` refuses a hand-back when a tracked `package.json` directory in `@installed` (`["assets"]`) has no `node_modules` (`handback.ex:101-117`).

## Evidence

RESHER `lane/tier156s`, 2026-12-09:
- tree `1827edae4dba` went red after 13 minutes on a missing Playwright;
- after `npm ci` it stayed refused on the recorded red;
- the commit landed only as a different tree.

## Decisions

- **Refuse before judging, record nothing.** A missing install says nothing about the tree. Recording no row keeps the tree judgeable once the packages are installed.
- **Share the hand-back's check.** `installed/1` moves to `Gatehouse.Packages.missing/1` (or the nearest existing module), and both callers use it with the same `@installed` set.
- **Only when no verdict is recorded.** A tree that is already green stays green, and the check is not needed to reuse it.

## Risks / Trade-offs

- [A product whose tests need no node packages but tracks `assets/package.json`] -> the refusal names the fix. `npm ci` is cheap. Hand-back refuses the same tree today.

## Forward review

### Related changes

None open on the commit gate or the hand-back package check (`mix gatehouse.openspec.related` on `commit_gate.ex` and `handback.ex`).

### Options

Two-way door: one function call before judging. Removing it returns today's behaviour.

### Load and time budget

One `git ls-files` and one `File.dir?` per directory: under 50 ms.

### Complexity

Linear in tracked `package.json` files.

### Resource bounds

No process, no file written.

### Recursion and re-entry

None.

### Failure and degraded mode

When `git ls-files` fails, the check passes, as the hand-back's does, and the gate judges as today.

### Security and tenancy

No tenant data. Nothing is downloaded.

### Public interface

The refusal message of the commit gate.

### Observability

Metric `commit_gate_reds_from_missing_node_modules` from `verdicts.jsonl` first findings: baseline 1, target 0.

### Second and third step

If other installs fail the same way (Python venvs, browsers), the same check grows a list of probes.

### Grounding

`packages/gatehouse/lib/gatehouse/commit_gate.ex:30-52`,
`packages/gatehouse/lib/gatehouse/handback.ex:85-117`,
`packages/gatehouse/lib/gatehouse/verdicts.ex:67-77`.
