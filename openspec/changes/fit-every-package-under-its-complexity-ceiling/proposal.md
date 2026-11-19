## Why

On 2026-11-07 `mix prepush` on `lane/land-2` ended its `complexity`
step `reported`, with findings in nine packages. The ceilings were set
on 2026-10-29 (`819ee523c`); the lanes since then grew the measures,
and since `budget-the-ratchets-with-headroom` (`7f3894e2d`,
`verification/FR-1092`) a limit finding counts for any diff that
touches the files it names. The land-2 diff against `main` touches
nearly every package, so every old overrun is now that landing's
finding. Stated exactly: in this tree the step never fails the gate
(`testing/FR-059`: an overflow is `warned`, exit 0), but a landing that
reads nine packages of findings cannot tell its own growth from old
debt, so it either lands over every ceiling or stops to argue.

`mix gatehouse.limits` on the land-2 head, whichever diff caused it,
lists 18 packages over a row:

- **Nine packages the land-2 gate prints:** `gatehouse` (`env_vars` 12
  over 2), `gatehouse_openspec` (`modules_over_400` 2 over 1, `env_vars`
  1 over 0), `lagrange_engine` (`config_keys` 1 over 0,
  `single_impl_behaviours` 9 over 8), `lagrange_gen` (`functions_over_40`
  11 over 7, `config_keys` 1 over 0), `lagrange_host` (every row is 0;
  1 module, 6 functions, 5 moduledocs, 2 env vars), `lagrange_hosting`,
  `lagrange_loop`, `lagrange_test_kit` (functions 3 over 2, moduledocs
  2 over 1, config keys 3 over 2, env vars 5 over 4) and
  `lagrange_web_kit` (moduledocs 53 over 48).
- **Nine more it prints once a diff touches them:** `lagrange_admin_kit`,
  `lagrange_ai`, `lagrange_app`, `lagrange_billing`, `lagrange_kernel`,
  `lagrange_model_access`, `lagrange_site`, `lagrange_storage`,
  `live_optimistic`.
- **Five packages have no `complexity.ceiling` at all:**
  `lagrange_billing`, `lagrange_hosting`, `lagrange_loop`,
  `lagrange_storage` and `live_optimistic`. Each reads as "no row" for
  every measure above zero.

Nothing says what to do about this, and nothing stops it from
returning. `mix gatehouse.handback` fails a lane only on a `failed` or
`blocked` step (`testing/FR-1034`), and a limit step ends `warned`, so a
lane that adds a fourth module over 400 lines to a package already over
its row hands back green. The debt then lands with the lane, and the
next landing meets it as its own.

## What Changes

- **Every package meets the row it has, package by package.** One task
  group per package, each ending with `mix gatehouse.limits` listing no
  complexity row of that package, so a landing can take the packages one
  at a time. A measure over its row is refactored away with behaviour
  unchanged, characterization tests first where coverage is thin (D1).
  **No ceiling row goes up.** That is the owner's condition for approving
  this change, and it covers the seven overruns an earlier draft meant to
  absorb (D3): each is removed by refactoring, not by moving the row.
  Rebased on 2026-11-19: lanes landed after approval pushed seven rows of
  `gatehouse` and `gatehouse_openspec` over. Those are held at their rows,
  not raised, and drafted for their own changes (D9); every other package
  fits by the end of this change, `lagrange_canvas` included.
- **A package with no row gets it from the tool, not by hand** (D2,
  `verification/FR-1145`): `mix gatehouse.complexity --write` adds the
  six rows at the measure, never above it. `--write --package DIR` writes one package
  only (`verification/FR-1146`), because the unscoped write touches every
  package and would put every package's change into one commit.
- **The seven overruns that looked unavoidable are refactored away**
  (D3, the owner's condition). `gatehouse` reads its twelve environment
  variables, and the names it reads through attributes, through one
  table, `Gatehouse.Env`, listed in its README and held equal to the
  reads by a test (`verification/FR-1148`). `lagrange_engine` reads
  `ash_domains` through the platform reader `Lagrange.Config`;
  `lagrange_gen` and `lagrange_site` read their one key from the app
  environment taken whole; `lagrange_host` reads `LAGRANGE_PATH` and
  `LAGRANGE_SERVICES_FILE` from the `vars` map its tasks already pass;
  `lagrange_test_kit` reads the repositories and `LOOP_REPORT` through
  the kit's own readers. No name is dropped and no
  knob changes, so no requirement here changes a knob's behaviour.
- **One reader for the Claude directory** (D4, `verification/FR-1147`):
  `Gatehouse.ClaudeDir.path/1` replaces four copies of the same
  `CLAUDE_CONFIG_DIR` read in `gatehouse`, `gatehouse_openspec` and
  `lagrange_loop`. This keeps `gatehouse_openspec` at its row of 0
  and gives `lagrange_loop` a first row of 4 instead of 5. An empty value is unset, as two of the four copies
  already treat it.
- **Debt cannot reach a landing again** (D5 to D7,
  `verification/FR-1149`, `coding-loop/FR-208`, `FR-209`): `mix
  gatehouse.limits --diff` lists each row the lane's own diff made worse
  than its base and the row at the base, and `mix gatehouse.handback` runs
  it in the trial merge and refuses a hand-back it lists, naming the one
  way out: lower the measure. Because the row is read at the base,
  editing a row never clears a line. The lane protocol and the landing
  reference say so. Overruns the diff did not worsen never refuse.

## Capabilities

### Modified Capabilities

- `verification`: `verification/FR-1145` to `FR-1149` (first rows, a
  scoped write, the Claude directory reader, the environment table of the
  gatehouse, the diff form of the limits report).
- `coding-loop`: `coding-loop/FR-208` (the hand-back refuses a lane
  that worsened a limit) and `FR-209` (the skills say so).

## Impact

- Source: `packages/gatehouse` (`Gatehouse.ClaudeDir`, `Gatehouse.Env`, `Gatehouse.EnvSurface`,
  `Gatehouse.Limits`, `Gatehouse.Handback`, the `gatehouse.complexity` and
  `gatehouse.limits` tasks, its README), and a refactor in each of the
  nineteen packages named in `tasks.md`. No product behaviour changes;
  the one visible difference is that an empty `CLAUDE_CONFIG_DIR` falls
  back to `~/.claude` in `lagrange_loop`'s skill lookup, as it already
  does in the hook check (D4).
- Ratchets: no row goes up; five packages gain a `complexity.ceiling` at
  their measured counts; rows that fall are lowered by the existing writer
  (`verification/FR-1090`), not by hand.
- Skills: `lagrange-lane-protocol/SKILL.md` and
  `lagrange-reviewer/references/landing.md`.
- Depends on `budget-the-ratchets-with-headroom` (the diff attribution
  and the band), `hand-back-a-lane-after-a-trial-merge`
  (the trial merge this refusal extends) and
  `give-each-loop-role-a-versioned-skill` (the lane protocol skill).
  `start-and-hand-back-a-lane-by-command` is a draft that also edits
  `Gatehouse.Handback` and the lane protocol; D6 says how the two meet.
