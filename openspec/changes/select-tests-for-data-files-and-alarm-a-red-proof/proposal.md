## Why

Three gates report a fault and let it through. The gate-limits audit of
2026-11-20 (design.md, Evidence) found:

- **A data file edit selects no test.** 360e6dc89 took the shipped
  `lagrange-lane-protocol` SKILL.md from 198 to 201 lines; the 200-line check
  (`packages/gatehouse_openspec/test/claude_plugin_test.exs:318`) went red on
  main 73c149197 and stayed red, because `tests.sources`
  (`./.gatehouse.exs:42-47`) lists no `priv` file and the test builds the
  path at run time, so `Gatehouse.Tests.Closure` has no edge to it. 1201
  tracked files live under `packages/*/priv` outside migrations, and 50
  commits touched 27 of them in the 30 days to 2026-11-20 (MEASURED
  2026-11-20, design.md, Evidence).
- **A failed nightly proof is silent.** Every product line of the host's
  nightly unit starts with `ExecStart=-`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-green-full.service.j2:8`),
  so systemd ignores its exit status: on 2026-11-18 the disk was full and the
  unit still showed "Finished". `lagrange-green` writes a red row only for a
  refused start or a green that could not move
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:15-17`),
  so a script that dies before its proof writes nothing anyone reads.
- **Complexity ceilings never block.** `Gatehouse.Complexity.blocking?/0` is
  `false` (`packages/gatehouse/lib/gatehouse/complexity.ex:32`); the audit
  reads `modules_over_400` 21 against a row of 9 and `env_vars` 30 against
  2. `fit-every-package-under-its-complexity-ceiling` refuses a hand-back
  that worsens a limit (`coding-loop/FR-208`), but a commit, a precommit and
  a prepush on main still let it grow.

## What Changes

- **A data file selects the tests that read it** (`testing/FR-1434`). A
  changed file under `packages/*/priv/**` selects every test whose string
  literals name it or a directory above it, and every test whose `# guards:`
  or `# protects:` header names it or a directory above it. A priv file no
  test names selects every test of its package, so a data edit never
  selects nothing.
- **A failed nightly unit raises an alarm** (`deployment/FR-514`). The unit
  runs every product through one entry that ends non-zero when any proof
  script did, and its `OnFailure=` unit writes a red `green-full` row with
  step `unit` through `lagrange-verdict`, which the verdict reactor already
  turns into an inbox item. When the row cannot be written, the alarm unit
  logs at priority `err` and fails, so it stays listed by `systemctl --user
  --failed`.
- **Complexity blocks growth in touched packages** (`testing/FR-1435`).
  The complexity step fails precommit and prepush on the lines `mix
  gatehouse.limits --diff` (`verification/FR-1149`) lists for packages the
  diff touches. Measures the diff did not worsen stay reported. This is a
  stated exception to `testing/FR-059`, which keeps every other ceiling a
  report.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: data files in test selection (`testing/FR-1434`) and the
  complexity block (`testing/FR-1435`).
- `deployment`: the nightly unit's alarm (`deployment/FR-514`).

## Non-Goals

- Blocking the next landing on a red full run, or staging only a green
  main: `block-the-next-landing-on-a-red-full-run` and
  `stage-a-main-whose-host-prepush-row-is-green` own those. This change adds
  only the alarm for a unit whose script failed without a row.
- Moving the 200-line rule into `skill_budget` (design D1 argues against it).
- Paying down complexity, or giving every package a first row:
  `fit-every-package-under-its-complexity-ceiling` (`verification/FR-1145`).
- Raising any row or ceiling, or blocking on a measure the diff did not
  worsen.
- Wiring `LAGRANGE_REACT_ALERT` on the host (design, open question 3).

## Impact

- App gatehouse: `Gatehouse.Tests.Closure` (`affected_in/3`, header and
  directory edges for priv files), `Gatehouse.Complexity` (`blocking?/0`
  and the touched-package filter), `packages/gatehouse/CHANGELOG.md`.
- App lagrange_host: the `loop_host` role's
  `lagrange-green-full.service.j2`, a new `lagrange-green-all` entry and
  `lagrange-green-alarm.service.j2`.
- Every lane: a priv edit now runs the tests that read it, and a diff that
  worsens a complexity line in a package it touches is refused.
