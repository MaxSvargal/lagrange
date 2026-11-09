## Why

RESHER, a product built on Lagrange, drafted a change to run its own
development through `lagrange_loop` instead of its private loop. Its
design (D8, in the RESHER repository at
`openspec/changes/166-run-development-through-lagrange-loop/design.md`)
read the package and listed eight places where a product cannot adopt
the loop without a bridge of its own: a module that fakes Lagrange's
gate command, a ban on critical changes, a base that moves per change,
a push hard-wired to `origin`. Each bridge lives in the product and
dies when Lagrange closes the gap, so the gaps are Lagrange's to close.

This change checked all eight against `packages/lagrange_loop` at
`6b2c973a3`. Seven are real, one is real in a narrower form, and none
was dropped:

- **G1, the package does not explain adoption.** `README.md` (18 lines)
  and `usage-rules.md` (21 lines) name the commands and say the
  `loop:` section exists. Neither gives the dependency form, a
  `.gatehouse.exs` skeleton, the host profile, how the skills get into a
  worktree, what the gate must report for the loop to catch gaming, or
  what landing does to the product's base.
- **G2, the check is `mix gatehouse.run`.** `Lagrange.Loop.Gate.check/4`
  (`gate.ex:38`) takes an argv head through a `:command` option that
  only a test passes; `Config` has no key for it, so a product with its
  own `mix precommit` and `mix prepush` writes a gate module that shells
  out to them.
- **G3, the landing is unconditional.** `Runner.land/3` (`runner.ex:399`)
  always rebases, merges `--no-ff` and moves the base with a
  compare-and-swap. A product whose orchestrator owns the base cannot
  have a run end on its branch.
- **G4, push is a flag on `origin`.** `Runner.push/2` (`runner.ex:441`)
  runs `git push origin BASE` when `loop: [push: true]`. The remote has
  no key, and the host profile (`coding-loop/FR-140`) cannot say that
  one host pushes and another does not, though that is the one thing
  that differs between a laptop and a server.
- **G5, narrower than reported: the preparation is fixed, but the
  hooks clash is partial.** `Worktree.prepare/1` (`worktree.ex:12`)
  always runs `mix deps.get`, `mix compile` and `mix gatehouse.githooks`.
  `Gatehouse.Githooks.install/2` already keeps a `core.hooksPath` that
  is set and is not gatehouse's, so a product whose repository config
  sets it is safe. A product that installs its own hooks some other way
  leaves the path unset, and the loop then points the worktree at
  gatehouse's hooks. The product also cannot add or drop a step.
- **G6, the waiting marker is `{operator: ...}` only.**
  `Tasks.runnable?/1` (`tasks.ex:37`) skips a task whose markers hold
  the key `operator`. The marker reader accepts keys of `[a-z_]+`
  (`gatehouse_openspec` `tasks.ex:13`), so a marker or a prefix in
  another script cannot be named. A side finding: the person marker
  `{person: ...}` of `verification/FR-1118` is not skipped either; the owner decided on 2026-11-07 that the
  default now skips it.
- **G7, text rules are the skill's.** The runner's own commit texts are
  fixed English words, but the task commit's subject carries the task's
  own text (`TaskCommit.message/3`), and `lagrange-lane-protocol` says
  "English only in every repository text". A product that writes in
  another language, or whose commit hook rejects the long dash, has no
  setting that tells the loop. Only a local copy of the whole skill
  overrides it.
- **G8, a critical change needs `mix gatehouse.mutate`.**
  `Preflight.mutants/1` (`preflight.ex:44`) matches the literal
  `gatehouse.mutate` in `finish: [critical:]`. A product with its own
  mutation command cannot run a critical change.

## What Changes

One rule shapes every item: **product behaviour lives in the `loop:`
section of the product's `.gatehouse.exs`, and every new key defaults to
what the loop does today, with one decided exception: the person marker
is skipped by default (`coding-loop/FR-217`).** Lagrange's own loop,
which sets none of them, runs unchanged apart from that. The only addition outside `loop:` is two host
profile keys, because push is what differs between hosts.

- **Adoption is written down and tested (`coding-loop/FR-212`).** The
  README gains a section "Adopt the loop in a product" whose skeleton is
  loaded by `Config.load/1` in a test, and `usage-rules.md` points to it
  and lists each `loop:` key. A test fails when a key has no mention.
- **A product names its commands (`coding-loop/FR-213`).**
  `loop: [gate_commands:]` maps a gate name to the argv that grades it,
  and `loop: [mutation_command:]` names the command a critical change's
  `finish: [critical:]` must run.
- **A run may end on its branch (`coding-loop/FR-214`).**
  `loop: [landing: :branch]` grades the finished branch with the finish
  gate and stops there: the base is not rebased onto, merged into or
  moved.
- **Push has a remote, and the host decides (`coding-loop/FR-215`).**
  `loop: [remote:]` names it; the host profile may set `push` and
  `remote` for its host. Under `landing: :branch` the pushed ref is the
  run's branch.
- **A product shapes the worktree preparation (`coding-loop/FR-216`).**
  `loop: [prepare:]` lists the commands; leaving
  `mix gatehouse.githooks` out leaves the product's hooks alone.
- **A product names what waits on a person (`coding-loop/FR-217`).**
  `loop: [wait_on: [markers:, prefixes:]]` extends the picker's skip
  rule with marker keys and literal text prefixes of any script.
- **A product sets the text rules (`coding-loop/FR-218`).**
  `loop: [text: [language:, dashes:]]` puts the language into every
  role's prompt, makes the shipped skills defer to it, and keeps the
  long and medium dash out of the commit subjects the runner writes.

## Non-Goals

- Changing what the loop does by default. Every default equals today's
  behaviour; the existing tests of the loop pass unedited.
- A product vocabulary inside the package. Each key takes a command, a
  list or a literal; the package names no product and no language.
- Planning runs. A passed plan still lands on the base
  (`coding-loop/FR-017`) whatever `landing:` says; a product that wants
  plans held does not mark changes `plan: ready`.
- The staging watch under `landing: :branch`. No run lands, so no
  `landed` event exists and staging waits; a product that wants staging
  uses `:merge`.
- Landing a ready branch. Moving the base is the orchestrator's act
  (`land-every-lane-through-one-queue`); this change only makes the run
  stop short of it and say where.
- Replacing the product's gates with gatehouse. A product may move
  there later (`gate_commands` then empties); nothing here forces it.
- The person marker's default. Whether `{person: ...}` joins the
  default skip list is a question for the owner (design, Open
  Questions); a product adds it with `wait_on: [markers: [...]]`.
- A per-gate timeout, retry or environment. The command's exit status
  is the verdict.

## Metric

- Product-side bridge modules needed to run a product's change through
  the loop: 1 for RESHER's draft (the gate bridge), plus a refusal of
  critical changes and a base that moves per change; target 0.
- Keys a product can set only by editing `lagrange_loop`: 6 (gate
  command, mutation command, landing mode, remote, preparation, text);
  target 0.
- Lines of adoption text in the package: 39; target a section that a
  test proves loadable.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-212` to `coding-loop/FR-218`.
  `coding-loop/FR-215` also widens the host profile's key list that
  `coding-loop/FR-140` closes (design D5).

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Config` (six keys and their
  validation), `Lagrange.Loop.Gate`, `Preflight`, `Land` callers in
  `Runner`, `Worktree.prepare`, `Tasks.runnable?`, `RolePrompt`,
  `HostProfile`, `Runner.push`, `Staging`'s grading call; `README.md`
  and `usage-rules.md`; the surface baseline gains the keys' readers
  only if a function becomes public (design D1).
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.TaskCommit` takes an
  optional text transform; the shipped `lagrange-lane-protocol` and
  `lagrange-reviewer` skills defer to the prompt's language field.
- No resource, migration or database change.

## Consumers

- RESHER, whose private loop starts at `scripts/pawl.sh` and whose draft
  change 166 moves its development onto this loop. The draft's design D8
  (`openspec/changes/166-run-development-through-lagrange-loop/design.md`
  in the RESHER repository) lists the gaps.
- Lagrange's own loop and orchestrator sessions, which set none of the
  keys; `.gatehouse.exs` at this repository's root has no `loop:`
  section.

Cost: for RESHER, a `loop:` section of about twelve lines and a host
profile on the server that sets `push` and `remote`; for Lagrange's own loop, none.

Escape hatch: delete the keys and the loop behaves as before, except
that a task waiting on a person file is no longer started (set
`wait_on: [markers: ["operator"]]` to start it). Every other default is
today's behaviour, and scenarios `coding-loop/FR-213/S2`,
`coding-loop/FR-214/S3` and `coding-loop/FR-218/S1` check it.

## Evidence

- RESHER's design D8, table G1 to G8, read 2026-11-07.
- The code lines named under Why, read at `6b2c973a3`.
