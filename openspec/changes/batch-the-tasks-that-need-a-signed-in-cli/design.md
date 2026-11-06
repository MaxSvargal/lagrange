## Context

`Lagrange.Loop.Preflight.run/2` (`coding-loop/FR-021`) checks, before a
change's first coder turn, that each change validates, the base ref
exists, the tools are on `PATH`, the coder's environment holds no
forbidden variable, the loop's database answers and the finish gate
passes on the base head. None of these asks whether the agent CLI is
signed in; a coder turn with a signed-out CLI fails in
`Lagrange.Loop.Agent.Cli` after the worktree, the gate and the prompt
are built. `mix lagrange.loop` has `setup`, `run`, `status`, `log` and
`answer`; no command reports readiness alone.

`Gatehouse.OpenSpec.PersonQueue` (`verification/FR-1065` to `FR-1068`)
turns unticked attended tasks (`(attended`, `{person:` or a heading
marked attended) into `external-action` items.

MEASURED 2026-11-06, 14 cores, 1-minute load about 60: `claude auth
status --json` exits 1 with `"loggedIn": false` when signed out, 231 to
273 ms over 4 runs.

## Decisions

### D1. The doctor is preflight without a change

`Preflight` splits into `machine/1` (base ref, tools, forbidden
environment, database, agent sign-in) and the per-change part
(validation, finish gate). `doctor` runs `machine/1` and prints one line
per check, `ok` or the reason and the command that fixes it, then exits
1 on any failure. `run` keeps calling both. The finish gate on the base
stays out of `doctor`: it is minutes of CPU, and `run` does it anyway.

### D2. Sign-in is an optional agent callback

`Lagrange.Loop.Agent` gains `@optional_callbacks auth_status: 1`,
returning `:ok`, `{:error, reason}` or `:unknown`. `Agent.Cli`
implements it with `claude auth status --json`, reading `loggedIn`; a
CLI with no such subcommand answers `:unknown`, which `doctor` prints
and does not fail on. The scripted test agent answers what the test
sets.

### D3. Refuse only when a task needs the CLI

`run` refuses on a signed-out CLI only when the change holds an
unticked task that is a `machine` task by D4: a coder turn needs a
signed-in CLI too, so in practice any refusal from D2 also stops the
first turn, but the refusal names the tasks and costs 0.3 s instead of
a built worktree.

### D4. A machine item in the queue

A task is a `machine` task when it is unticked and attended and its
text says `{person: machine}`, runs `mix test.live`, or sets
`LAGRANGE_INTEGRATION_CLI`. It becomes a `machine` item instead of an
`external-action` item, with `command: "mix lagrange.loop doctor"` and
the reason naming the change and task. The queue lists `machine` items
together, after approvals.

## Reuse record

- `Preflight`'s checks are reused, split, not rewritten.
- `PersonQueue`'s attended-task parsing (`@attended`, `@task`) decides
  machine tasks; only the classification is new.
- The tier table in `packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs`
  names `LAGRANGE_INTEGRATION_CLI`; D4 matches that switch name.

## Enforcement

`coding-loop/FR-148` in `packages/lagrange_loop/test/lagrange/loop/doctor_test.exs`
with the scripted agent; `verification/FR-1110` in
`packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`.
Both run under `package_tests`. The live `claude auth status` call is
covered by the `:integration_cli` tier only.

## Risks

- The CLI's JSON shape changes. D2 reads one key and answers `:unknown`
  when it is absent, so a shape change warns and does not block.

## Open Questions

None.
