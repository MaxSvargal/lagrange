## Context

Three gates see a fault and let it pass.

**Test selection.** `Gatehouse.Tests.Closure.affected_in/3` selects the
tests a diff reaches through edges: a string literal naming a project file
is an edge, and `@moduletag closure: :tree` scans the whole tree. The files
it scans are `tests.sources` (`./.gatehouse.exs:42-47`): `lib`, `test_kit`,
`dev` and `test` under each package, no `priv`. `claude_plugin_test.exs`
reads the shipped skills by joining path pieces at run time, so no literal
names `SKILL.md`; its only link to them is the header `# guards:
priv/claude_plugin` (line 3), which selection does not read. A skill edit
therefore selected nothing, and the 200-line check (line 318) went red on
main.

**The nightly proof.** `lagrange-green-full.service` runs one
`ExecStart=-lagrange-green MIRROR HELPER REPO` per repository marked
prepush. The `-` lets the next repository run after one fails, and also
makes the unit end "Finished" whatever happened. `lagrange-prepush` writes
the `green-full` row of a proof that ran (`deployment/FR-359`);
`lagrange-green` adds a row for a refused start or a green that could not
move. A script that dies before either, as on the full disk of 2026-11-18,
writes nothing. `block-the-next-landing-on-a-red-full-run` and
`stage-a-main-whose-host-prepush-row-is-green` act on red rows; neither
creates a row for a unit that failed without one.

**Complexity.** `Gatehouse.Complexity` measures each package and reports;
`blocking?/0` is `false` (`complexity.ex:32`), as `testing/FR-059` requires
of every ceiling. `fit-every-package-under-its-complexity-ceiling` adds
`mix gatehouse.limits --diff` (`verification/FR-1149`, task 1.2, open) and
refuses a hand-back that worsens a limit (`coding-loop/FR-208`, task 1.3,
open). A commit, precommit or prepush outside a hand-back still passes.

## Goals / Non-Goals

**Goals:**

- No data file edit selects zero tests.
- A failed nightly unit always leaves a red row, or a failed alarm unit.
- A diff cannot grow complexity in a package it touches.

**Non-Goals:** as the proposal lists.

## Decisions

### D1: priv files select their readers; the 200-line rule stays a test

Two options were on the table.

- **A, chosen: data files select their readers.** A priv file selects tests
  whose literals name it or a directory above it, tests whose `# guards:`
  or `# protects:` header names it or a directory above it, and otherwise
  its whole package. It fixes the cause the audit names (a dependency read
  at run time is invisible) for all 1201 priv files: the 200-line check, the
  two other line checks (`lane_commands_skill_test.exs:54`,
  `lane_push_skill_test.exs:28`), the Ansible role files of lagrange_host,
  the kernel's and engine's data. The headers are already there: three
  gatehouse_openspec tests guard `priv/claude_plugin`.
- **B, rejected: move the 200-line limit into `skill_budget`.** It fixes one
  rule of the three, leaves every other priv reader blind, and
  `skill_budget` reads `.claude/skills` by default (word ceiling 560), not
  the shipped `priv/claude_plugin` skills, so it needs a second directory
  setting as well. The next data-file regression would repeat the incident.

The package fallback costs at most one package's tests for a priv edit no
test names; 50 commits touched priv in 30 days, so it runs about twice a
day. A precise edge set cannot prove its own completeness; the fallback
does.

Header parsing: each whitespace-separated token of a `# guards:` or `#
protects:` line that starts with `priv/` or `packages/` is a path, resolved
against the test's package; other tokens (ids, words) are ignored.

### D2: one entry runs every proof, and `OnFailure=` raises the row

`lagrange-green-all REPO...` replaces the `-` lines: it runs each proof in
turn, records each non-zero exit in `$XDG_RUNTIME_DIR/lagrange-green-all.failed`
(one `REPO STATUS` line, file emptied at start), and exits 1 when any
failed. Without the `-`, systemd marks the unit failed and starts
`lagrange-green-alarm.service`, whose command reads that file and writes a
red `green-full` row with step `unit` for each repository named, or every
repository when the file is missing (the entry itself died). The reactor of
`coding-loop/FR-355` already turns a red row into an inbox item, so no new
channel is needed.

If `lagrange-verdict` cannot write (the full disk again), the alarm logs at
priority `err` and exits 1, so `systemctl --user --failed` lists it and the
journal holds the reason. Alternatives: `ExecStopPost=` with `$SERVICE_RESULT`
(rejected: runs on success too and needs its own branching; `OnFailure=` is
the pattern the backups role already uses); keeping the `-` and adding a
last `ExecStart=` check (rejected: a dead entry still could not say which
repository failed).

### D3: complexity fails only on what the diff worsened, in what it touched

`Gatehouse.Complexity.blocking?/0` becomes true, and its findings split in
two: lines `Gatehouse.Limits.worsened/2` (`verification/FR-1149`) returns
for touched packages are failures; every other overflow is marked reported,
as now. Rows are read at the base, so raising a row in the same diff does
not pass. This is an explicit exception to `testing/FR-059`, written as a
new requirement that names it, because `end-every-gate-warning` modifies
FR-059 itself; folding the exception into FR-059's text waits for that
change (open question 1).

## Risks / Trade-offs

- [Package fallback runs many tests for a lagrange_host role file] -> a
  test header naming the role directory narrows it; the measurement of 5.1
  counts fallback runs.
- [A long-standing overflow is refused on an unrelated edit] -> no: only a
  line the diff worsened fails (S2).
- [The alarm unit writes rows for repositories that passed when the status
  file is lost] -> a spurious red is visible and cleared by the next
  night's pass; a silent failure is not.

## Migration Plan

Gatehouse changes ship with the next pin of each product. The host unit
changes on the next converge of dev1 (person step 4.1). Rollback is a
revert and a converge; no data is migrated.

## Open Questions

1. **Fold the complexity exception into `testing/FR-059`'s own text?**
   Recommended: not in this change; add FR-1435 now and fold it when
   `end-every-gate-warning`, which modifies FR-059, archives. The
   alternative, a MODIFIED FR-059 here, would collide with that change's
   delta.
2. **Should the package fallback apply to the whole `priv` tree of
   lagrange_host (443 files)?** Recommended: yes, as written; a lane that
   edits a role file and runs no test is the failure being fixed. The
   alternative is a list of untested priv globs, which hides the next
   incident.
3. **Wire `LAGRANGE_REACT_ALERT` on the host so the alarm also reaches a
   person directly?** Recommended: yes, in a separate change; it is unset
   on the host today, and `Lagrange.Loop.IdleRedAlarm` reports "no alert
   channel". The row path of D2 works without it.
4. **Block on complexity in a package the diff touches only through a
   test file?** Recommended: no; a package counts as touched when a file
   under its `lib` changed, which is what the measures read.

## Evidence

- `./.gatehouse.exs:42-47`: `tests.sources` without `priv`.
- `packages/gatehouse_openspec/test/claude_plugin_test.exs:3` (`# guards:
  priv/claude_plugin`) and `:318` (`lines < 200`).
- `packages/gatehouse/lib/gatehouse/tests/closure.ex:1-9`: the edge rules.
- 360e6dc89 (198 to 201 lines), main 73c149197 red, fix ee2ff0944 only in
  `land-loop-gaps-1120`: the gate-limits audit, row 22.
- 1201 tracked files under `packages/*/priv` outside migrations; 50
  commits touching 27 of them from 2026-10-21 to 2026-11-20: MEASURED
  2026-11-20 with `git ls-files` and `git log --since` in this lane.
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-green-full.service.j2:8`:
  `ExecStart=-`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:15-17`:
  the rows the script writes.
- Full disk on 2026-11-18 with the unit "Finished": the audit, row 25.
- `packages/lagrange_host/priv/ansible/roles/backups/templates/product-backup-unit.service.j2:4`:
  the `OnFailure=` pattern.
- `packages/gatehouse/lib/gatehouse/complexity.ex:32`: `blocking?, do: false`.
- `modules_over_400` 21 against 9, `env_vars` 30 against 2: the audit,
  row 19, from the task description (not re-measured).

### Reuse record

- `Gatehouse.Tests.Closure.affected_in/3` and its literal scan: extended
  with two edge kinds and one fallback.
- `Gatehouse.Limits.worsened/2` (`verification/FR-1149`): the only source
  of what fails.
- `lagrange-verdict`, the verdict reactor and the backups role's
  `OnFailure=` pattern: reused.
- Considered and not used: `Gatehouse.SkillBudget` (D1, option B);
  `Gatehouse.Handback` limits run (`coding-loop/FR-208`, hand-back only).

## Forward review

### Related changes

- `block-the-next-landing-on-a-red-full-run` (depends on): blocks a landing
  on a red `green-full` row; the alarm's row reaches it.
- `stage-a-main-whose-host-prepush-row-is-green` (depends on): stages only a
  green main; a red `unit` row keeps a failed night out of staging.
- `fit-every-package-under-its-complexity-ceiling` (depends on): provides
  `limits --diff` and first rows; this change uses them in the gates.
- `end-every-gate-warning`: modifies `testing/FR-059`; see open question 1.

### Options

D1 compares A and B; D2 compares `OnFailure=`, `ExecStopPost=` and a last
check line; D3 rejects blocking on every overflow (it would refuse every
lane while 21 > 9 stands).

### Load and time budget

Selection reads each test's header once more in the scan it already does.
`limits --diff` time is measured by fit-every-package task 1.2; this change
adds no new measure.

### Complexity

One edge kind, one fallback, one wrapper script of about 30 lines, one
alarm unit, one filter in the complexity step.

### Resource bounds

One status file of one line per repository.

### Recursion and re-entry

The alarm unit has no `OnFailure=` of its own, so it cannot loop.

### Failure and degraded mode

An unreadable status file alarms every repository; an unwritable row fails
the alarm unit visibly.

### Security and tenancy

No new input; repository names come from the role's rows.

### Public interface

`--explain` causes `literal`, `header`, `package`; the `unit` step of a
`green-full` row; the `lagrange-green-all` entry.

### Observability

The red row, the inbox item, and `systemctl --user --failed`.

### Second and third step

Once FR-059 is folded, the other ceilings can be weighed one by one; that
is the owner's decision, not this change's.

### Grounding

Every figure is cited in Evidence.
