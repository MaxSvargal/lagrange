# Testing pipelines, actions and recorded runs

Read this when testing what a pipeline, a role or a flow does, when writing
an action's examples companion, or when recording or replaying a run.

## Test a pipeline with the engine's kit

A test of what a pipeline does states the pipeline, the replies its roles
give and what it expects; the kit (`Lagrange.Engine.Test`,
`engine/FR-445`–`FR-449`) builds the rest.

A pipeline test sits in one of three tiers (`agents/FR-474`), the
cheapest that can see its subject:

1. **Decision.** What a role makes of one reply (grounding, accept or ask,
   a re-ask, a refusal) is `decide(role, reply, input)`: the role's own
   `decide/2`, with no run and no database. The engine calls the same
   function inside the stage.
2. **One stage.** What a stage writes beyond its decision (a row, an
   event, the job it queues) is `run(pipeline, instruction, from: role,
   until: :next, ...)`: one role's stages, stopped before the next role.
3. **Path.** A hand-off, a gate decided and resumed, a retry, an
   escalation: a full kit run, one test per path, bound with `until:`
   when its subject ends at a hand-off.

* **Case.** `use Lagrange.Engine.Test.Case, async: true` checks out the
  sandbox, binds all six engine ports to their fakes for this test and its
  tasks, and gives `scope`, `tenant` and `project`, from the app's
  `config :lagrange_engine, Lagrange.Engine.Test, glue:`
  (`Axonn.TestSupport.EngineTestGlue`).
* **Decide.** `decide(:planner, reply, pass: :brief, input: %{...}, plan:
  %{...}, known: %{...})` returns the role's decision: `{:ok, output}`,
  `{:reask, detail}` or `{:error, outcome, detail}`. `reply` is a map or
  the model's text; `phase` is `:execute` unless given. A role with no
  decision of its own accepts the reply unchanged. A test of this tier
  uses `ExUnit.Case` and imports `decide: 3`.
* **Script.** `script(:planner, [reply, ...])` sets a role's model replies
  in order. A map reply is the role's structured output; a turn past the
  script raises naming the role and the turn. An unscripted role gets the
  fake's fixed reply.
* **Run.** `run(Axonn.Build.Pipeline, instruction, scope: ctx.scope,
  route: :app_feature)` admits the run and drains it in the test's process
  until it ends or parks. The `Report` holds `run`, `stages`, `verdicts`,
  `gate`, `artifacts` and `events`. `answer(report, action, inputs)`
  decides the open gate and drains again (options: `inputs:`, `drive:
  false`, `Gates.decide/4`'s); an undeclared action raises
  unless `refuses: true` (`testing/FR-034`, step `gate_answers`). After a
  gate decided through the product's own module
  (`AcceptanceAnswers.answer/3`, `Gates.expire/2`), `resume(report)`
  drains and reads again.
* **Stop at a hand-off.** `run(pipeline, instruction, until: :coder, ...)`
  stops the drive before any stage of `:coder` starts. Its job stays
  queued and the report's `stop` is `{:until, :coder}`. `until(:coder)`
  sets the same bound for every later drive in the test (`answer`,
  `resume`, `signal`, `tick`); `until(nil)` clears it. A run that ends or
  parks first stops as it would without the bound, and `resume/1` without
  a bound runs the queued stage.
* **Run one role.** `from: role` (or `{role, pass}`) admits the run at
  that role's stage instead of the route's start; `input:` is merged into
  that stage's input. `until: :next` stops before the first stage of any
  other role, with `stop` `{:until, next_role}`.
* **Admit first.** `admit(pipeline, instruction, opts)` takes `run/3`'s
  options and queues the route's first stage undrained, for a test that
  prepares the run's world before `resume(report)` drives it.
* **Flows.** `run(flow, input_map, scope: scope)` is `start(flow, input,
  opts)` then a drive. `signal(report, name, payload)` sends the run a
  signal and drives it on; `tick(report, ms)` moves the clock `ms` on and
  drives the jobs now due, a wait's next check and a stage's snooze alike.
* **Why it stopped.** Each drive drains `:stages`, `:run_reconcile` and
  `:experiments`, and the report's `stop` says why it ended: `:ended`
  (the run is terminal), `:gate` (parked at `report.gate`), `:signal`
  (waiting with nothing scheduled), `:timer` (a job waits for the
  clock; `tick/2` it) or `{:until, role}` (the next stage is the bound
  role's). Anything else raises, naming the run, its state, stage and
  jobs left: a drive past 50 rounds, one still running at
  its deadline (30 s, or `within(ms)` for the rest of the test), or one
  that ran out of work with none of those reasons.
* **The clock** (`testing/FR-040`). A drive runs on a fake clock moved to
  the next due job. A test that binds or ticks it, or starts a flow, owns
  it: drives stop at `:timer`. `real_clock: true` keeps wall time.
* **Adapters.** `config/test.exs` names the fakes. `Axonn.DataCase`,
  `ConnCase` and `BrowserCase` bind the platform adapters by name; a plain
  `ExUnit.Case` that drives one binds it with `Lagrange.Engine.Test.bind/2`.
* **Coverage.** `mix engine.test.coverage --pipeline Axonn.Build.Pipeline
  [files]` lists the stages, gates, artifacts and checks no kit test
  reached.

`apps/axonn/test/axonn/build/acceptance_answers_test.exs` is the worked
example.

## Examples and contracts

An action states what it promises in its resource, and its tests are
data beside it (`verification/FR-001`–`FR-011`).

**Declare.** Add `Lagrange.Resource.Verification` to the resource's
extensions and a `verification` section:

```elixir
verification do
  outcomes :withdraw, [:ok, {:invalid, :amount}, :forbidden]
  ensures :withdraw, {Ledger.Checks, :balance_dropped?}
  untested :refund, "exercised only through the billing provider's sandbox"
end
```

`ensures` names `fun(result, changeset)` (or `(result, query_or_input)`
for read and generic actions), a boolean on data already loaded. In test
a broken one raises `Lagrange.Verification.Violated`; in prod it is recorded
as an `Lagrange.Verification.Violation` row and the action's result stands.

**Write the companion.** One `*_examples_test.exs` per action, under
`apps/axonn/test`, one `example` per declared outcome:

```elixir
defmodule Lagrange.Billing.LedgerWithdrawExamples do
  use Lagrange.Examples, for: {Lagrange.Billing.Ledger, :withdraw}

  example :withdraws do
    given ledger: {Lagrange.Billing.Ledger, balance: 10}
    on :ledger
    input amount: 3
    expect %{balance: 7}
  end

  example :refuses_an_overdraft do
    given ledger: {Lagrange.Billing.Ledger, balance: 1}
    on :ledger
    input amount: 3
    outcome {:invalid, :amount}
  end
end
```

- `given name: {Resource, attrs}` seeds a row in the example's tenant
  without running an action; missing `belongs_to` parents come from the
  `Generators`. `on` names the row an update or destroy runs on.
- `actor` is `:member` (default), `:platform_admin`, `:anonymous`,
  `:other_tenant` or `:operator`. A tenant-isolated resource needs an
  `:other_tenant` example, and an operator-access one an `:operator`
  example.
- `outcome` is `:ok` (default), `:forbidden` or `{:invalid, field}`.
  `expect` matches a map as a subset and a list element by element.
- `fakes [{Port, script}]` scripts a port's fake (`config :lagrange_engine,
  Lagrange.Examples, fakes:`) for that example only. A companion that
  scripts fakes runs `async: false`: each example resets every fake.
- `{:given, name, field}` in a `given`'s attrs, `input`, `state` or
  `expect` stands for that field of the row `name` (or of `:tenant`,
  `:actor`) once built, so two rows share an environment.
- Pin every attribute the subject reads. The seed generator fills an
  unset one at random (`released_at`, `inserted_at`, `verified_at`).
- A flow step's outcome is its return; a branch's or a wait's is the
  arm. A wait's arms are its next step, its `on_deadline` step and
  `:waiting`; `waited ms` sets how long it has waited.

The build refuses a companion that misses a declared outcome or a
required actor, naming each one. Each example is one test tagged
`subject: "Lagrange.Billing.Ledger.withdraw/withdraws"`.

**Choose the tool.**

- An action's paths: an example per outcome.
- A rule over many inputs: an `ExUnitProperties` property in the
  companion, which is an ordinary ExUnit module.
- A pure helper: a doctest. Anything an example cannot state (a
  browser, a timing, a process crash): a plain test with a requirement id.

**The `setup` escape.** `setup {Module, :fun}` receives the built map
(`:scope`, `:tenant`, `:actor`, each given row) and returns it changed,
for state the `given` form cannot build. The suite counts escapes
(`Examples: n, setup escapes: n, untested: n` at its end), so their
growth shows.

**`untested`.** An action with no examples states why. The reasons are
counted against `apps/axonn/untested.ceiling`; a ceiling falls freely and
rises only by a committed edit.

**What the gates check.**

- `mix lint.examples` (precommit on the diff, prepush on the tree): a
  changed action of a verified resource has a companion or an `untested`
  reason.
- `mix lint.tautology`: no `ensures` check and no `expect` runs the action
  it checks; restate the expected value instead.
- Overlap registry: a test's key is its `subject` or `scenario` tag.
  One module's tests may share a key; under `prepush` a key two modules
  hold fails the run; merge or re-key them.
  An unkeyed test is counted, never failed. (check: packages/lagrange_engine/lib/lagrange/test_kit/examples/formatter.ex)
- The suite's end lists declared outcomes no loaded companion covers.

Flow steps join the same kit with `Lagrange.Engine.Flow`.

## Recording and replaying a run

A run's `executor_mode` (`engine/FR-419`–`FR-423`) is `:live` by default.
`:record` keeps each executor call's reply and workspace effects as an
`:executor_recording` artifact under the call's request key; `:replay`
(admitted only with `origin: :replay`) serves them instead of the executor.
A call whose key has no recording ends the run with `:recording_missing`;
its `detail` names the key, the nearest recorded key and the differing
components. A replayed invocation has `origin: :replayed`, reports the
recorded cost, opens no budget call and is not in `tenant_spend`.
(check: apps/axonn/test/promoted/replay_runs_from_recordings/record_and_replay_test.exs:96)

* **Record.** `mix axonn.experiment.replay --mode record` admits each pair's
  runs in `:record`; `--mode recorded --from REPLAY_ID` replays one at zero
  estimate. In a test, `Axonn.Engine.Test.RecordedRuns` drives a planner run
  on `CountingExecutor` in either mode.
* **Export.** `mix axonn.recordings.export REPLAY_ID --to DIR --reason WHY`
  writes `DIR/<item>/<arm>/<operation>-<ordinal>-<digest>.json` and a
  manifest beside them (each run's spec and recorded outcome). It refuses a
  replay with a run outside the house tenant, and one whose recordings hold a
  line on the `Recording.Secrets` deny-list, naming each, and writes nothing
  then.
* **Re-record.** A changed prompt, executor version or input changes the key,
  so its replay ends `:recording_missing` with the components to blame.
  `mix fix --golden` records each golden set afresh and replaces it when only
  the fields its manifest lists as `volatile:` moved; otherwise it keeps the
  set and names the item, field and both values. Review the diff for tenant
  content before committing.
* **Golden set offline.** Sets live in
  `apps/axonn/test/fixtures/recordings/golden/<set>/v<n>/`;
  `Recording.replay_fixtures/2` replays the newest version with
  `network: :deny`, and `apps/axonn/test/eval/golden_set_offline_test.exs` runs every set
  async on `Credentials.None`.

Committed single-stage fixtures live in `apps/axonn/test/fixtures/recordings/`
and play through `Axonn.TestSupport.RecordingDriver`.
