## Evidence

A product's production, the 30 days to 2026-11-17, as the operator
reported it to the lane:

- `mix ash.codegen run_01a1c033_2` exited 1: "Waiting for lock on the
  build directory (held by process 23425) error: module Iter is not
  loaded and could not be found │ require Iter └─
  lib/reactor/step/map.ex:9:3: Reactor.Step.Map". The same error ended
  three consecutive attempts of one run, so a plain retry of the skipped
  form does not clear it. A test step said "Compilation error in file
  lib/app/accounts/user.ex ** (UndefinedFunctionError) function
  Spark.Dsl...". The dev server (`mix phx.server` with the code reloader)
  shares the sandbox's `_build/dev`.
- The serve step: "<route> never answered: %Req.HTTPError{protocol:
  :http1, reason: {:invalid_request_target, \"<route>\"}}", the route
  being the contacts page written in Cyrillic.
- Proof step p50 in ms: test 10930, probe 7524, codegen 4357, migrate
  4354, seed 4108, audit 3612, routes 3070, wiring 2469, compile 2365,
  serve 238. The `check` tool: p50 23.6 s, 184 calls, 9070 s.
- Two verifier rejections: `/owner` showed only a "Messages" link.

## D1. The rerun with the check (`agents/FR-548`)

The skipped form writes its stdout and stderr to two files under
`_build/` (which exists whenever the marker does) and, when it exits
non-zero with a signature in either, deletes them and the marker, says on
stderr that it runs again, and runs the checked form, which writes the
marker again on success. Otherwise it prints both files to their own
streams and answers its own status. `Script.run/3` reads output only
after the command exits, so holding it in files changes nothing a caller
sees.

A rerun is bounded to one: the checked form never loops. A module "not
loaded" and the build lock are mix's own words for another mix holding
the tree. An `UndefinedFunctionError` counts only inside a compilation
error, the form a dependency module missing at compile time takes; a
test that raises one at run time is the coder's failure and is not
rerun. A genuine compilation error that raises one costs one extra
checked run and still fails.

Rejected: retrying the skipped form (the evidence shows three in a row
fail the same way); always running the checked form (it costs the 2 s
the skip exists to save, on every step).

## D2. The encoded request target (`sandbox/FR-319`)

`URI.encode/2` with `URI.char_unescaped?/1` plus `%` kept: reserved
characters (`/`, `?`, `#`) stay, an escape already present stays, and
anything else is encoded. Every request the probe makes (`serves/3`,
`links_served/2` and the redirects they follow) goes through one
`url/2`. Failure texts keep the route as given.

`LagrangeApp.Probe` dispatches in-process through `Phoenix.ConnTest`,
whose test adapter takes a raw non-ASCII path and whose router decodes
each segment; it sends no request target, so it does not have the bug.

## D3. Fast output on the enterprise plan (`model-access/FR-077`)

`PlanCap.fast_output` (boolean, default `false`) is the grant; `Seed`
ships it `true` for `enterprise` only and upgrades a shipped enterprise
row that predates it, never an operator's row. `Profiles.Loader` carries
it in the cap map, `Profiles.resolve/2` copies it to
`Resolved.fast_output`, and `Profiles.launch_opts/1` adds `fast: true`.
The engine does not know which models offer fast output: the backend
decides with `Catalog.fast?/2`, true only on the Anthropic API for a
model the catalog gives `fast_usd_per_mtok` (Opus 5.5, $8 / $40 per
MTok). The CLI gets `--settings {"fastMode":true}` (Claude Code has no
flag or env that turns fast mode on; `--settings` loads as flag settings,
which `--setting-sources ""` does not drop); the API backend sends
`"speed": "fast"` and prices the call at the fast rates. `values_json/1`
adds `"fast_output"` only when granted, so no other manifest digest moves.

Unverified here (no real model call): that the CLI's `-p` mode honours
`fastMode` from `--settings` on the subscription the platform runs on,
which needs usage credits and, on Team or Enterprise, the owner's
enablement; that the stream reports which speed ran. A CLI run's cost is
the CLI's own `total_cost_usd`, so it includes the fast price; the
per-turn reservation still estimates by tier (`usd_per_token/1`) and
under-reserves a fast Opus turn by about half.

Rejected: a profile field (fast output is a commercial grant, which the
cap holds); a new engine port call (the backend already knows the
model).

## D4. A rung names a model (`agents/FR-549`)

A rung may carry `"model"`, a model the catalog holds (`Profile.cast/1`
refuses another). At launch it replaces the model the rung's (clamped)
tier binds, on that binding's provider and backend, when the provider
carries it and no tier at or below the cap's `max_tier` is the only kind
that binds it: a model that only tiers above the cap bind is not run,
and the tier's model stands. A model no tier binds (Sonnet 5.5 in
production, where both `balanced` and `reasoning` bind Opus 5.5) is
allowed; only an operator writes layers.

The operator's experiment, run in a production `iex` (the build pipeline
declares routes `brief`, `app_tweak`, `app_change` and `app_feature`;
an experiment names routes, not pipelines). The treatment arm's coder
layer replaces the whole ladder, so attempt 1 must restate the plan's
own first rung, and the experiment names that one plan: the shipped
coder ladders are `pro` `high, xhigh`, `business` `high, xhigh` on
`reasoning`, `enterprise` `xhigh, max`.

```elixir
require Ash.Query

operator =
  Lagrange.Operators.Operator
  |> Ash.Query.filter(email == ^"OPERATOR_EMAIL")
  |> Ash.read_one!(authorize?: false)

opts = [actor: operator]
reason = "Measure coder repair attempts on Sonnet 5.5 at low effort"

{:ok, experiment} =
  Lagrange.Engine.define_experiment(
    %{
      key: "coder-repair-sonnet-low",
      hypothesis:
        "Coder attempts 2 and up on Sonnet 5.5 at low effort pass as often " <>
          "as on Opus 5.5, faster and cheaper",
      routes: [:brief, :app_tweak, :app_change, :app_feature],
      plans: [:pro],
      allocation_percent: 50,
      guardrails: %{"wall_rate" => 0.10, "failure_rate" => 0.05, "cost_ratio" => 1.0},
      min_runs_per_arm: 60,
      reason: reason
    },
    opts
  )

{:ok, _control} =
  Lagrange.Engine.add_experiment_arm(
    %{experiment_id: experiment.id, key: "control", control?: true, weight: 1, reason: reason},
    opts
  )

{:ok, treatment} =
  Lagrange.Engine.add_experiment_arm(
    %{experiment_id: experiment.id, key: "repair-sonnet-low", control?: false, weight: 1, reason: reason},
    opts
  )

{:ok, _layer} =
  Lagrange.Engine.publish_profile_layer(
    %{
      subject: "coder",
      scope_kind: :arm,
      scope_key: treatment.id,
      settings: %{
        "ladder" => [
          %{"effort" => "high"},
          %{"effort" => "low", "model" => "claude-sonnet-5-5"}
        ]
      },
      note: reason,
      author_id: operator.id
    },
    opts
  )

{:ok, _running} = Lagrange.Engine.start_experiment(experiment, %{reason: reason}, opts)
```

Guardrails: the shipped wall and failure rates (0.10, 0.05), and a cost
ratio of 1.0, since the arm exists to be cheaper. `min_runs_per_arm: 60`:
only runs whose coder reaches a second attempt differ between the arms,
so the arms need more runs than the shipped 30 to hold enough of those.
A second treatment arm for fast output needs an enterprise plan and an
arm layer with no ladder change; it is left until an enterprise tenant
runs.

Rejected: a new tier (a fourth tier changes every cap and screen); a
rung that names a tier (in production no tier binds Sonnet 5.5).

## D5. The owner list (`platform/FR-273`)

`mix lagrange_gen.gen.owner_list RESOURCE` writes one shared function
component, `<Web>.OwnerLists.rows/1`, and inserts one
`<Web>.OwnerLists.rows resource={...} title="..." />` per resource before
the owner page's `</main>`, beside the `owner-pages` links other
generators add. The component reads the columns and the newest-first
timestamp from `Ash.Resource.Info` at render time, so a field added later
shows without a rerun, and reads with `authorize?: false`: the owner
area's password is the gate. It composes `owner_area` when the
application has none. The coder's `generate` tool lists every
`lagrange_gen.gen.*` source with its `@shortdoc`, so the generator is on
its menu with no product change.

Rejected: a page per resource (`platform/FR-242` holds the owner pages
that act on rows); columns fixed at generation time (they go stale).

## D6. A warm mix node (design only)

Each mix proof step is a fresh `sh -c` through
`Lagrange.Hosting.execute_in_sandbox/3`, so each pays the BEAM boot, Mix
start, deps load paths and the compile check: about 2 s, eight or nine
times a `check`.

The smallest design that removes the repeated boots: a warm node per
sandbox and build directory, `elixir --sname lagrange_warm_<env>
--cookie <per-sandbox secret> -S mix run --no-start --no-halt -e
"LagrangeApp.Warm.serve()"`, started by the first mix step of a turn
(`sandbox/FR-312`) and stopped when the sandbox stops. `MixCommand`
then sends a step as `erl -noshell -sname c -eval` RPC (about 0.3 s)
calling `Mix.Task.rerun(task, args)` under a captured group leader, the
exit caught as the step's status. Read-only tasks (`run` probes, routes,
audit, wiring) gain the most and risk least; `test` stays cold, since
ExUnit does not rerun reliably in one VM, and so do `compile` and
`ash.codegen`, which change the node's own code.

Not built here because it is not contained: `execute_in_sandbox/3`
waits for the command to exit and has no process that outlives a step;
the node needs a lifetime, a secret, a health check and a cold fallback;
and no test kit runs a real sandbox. Expected gain: about 2 s on each
warm step, 8 to 10 s of a 23.6 s `check`.

A cheaper step on the product side needs no platform change: run
consecutive steps that share a build directory and need no output of
their own between them (codegen, migrate, seed: 12.9 s at p50) as one
`mix do a + b + c` with a marker echoed between them, which saves two
boots and keeps D1's rerun for the batch.

## D7. A mix turn per build directory (`sandbox/FR-312`)

`Script.in_turn/3` keys the turn on `{Script, id, env}`, `env` from the
command's `MIX_ENV=(\w+)`, and `nil` (the default turn) when the command
sets none or sets `dev`, since both build into `_build/dev`. A suite run
with `MIX_ENV=test` builds into `_build/test` and no longer waits for the
dev probe. A non-mix command still never waits, and a nested call by the
holder still runs at once (`:global.trans` with the caller in the lock
id).

## D8. A sub-agent's call names its spawner (`engine/FR-545`)

The harness puts `parent_tool_use_id` on every `assistant`, `user` and
`stream_event` envelope a sub-agent produces, `null` at the top level.
`Cli.Events.tool_events/1` copies a non-empty one onto each fact as
`:parent_tool_use_id`, and `ToolCalls.payload/2` writes it beside
`"tool_use_id"` only when present, so a top-level row and every older
row are byte for byte as before. The canvas groups a sub-agent's calls
under the spawning call by that key.

## D9. `Agent` in the build tools (`agents/FR-550`)

The pinned CLI (2.1.280, `lagrange_agent_cli_version`) defines the
sub-agent tool with `name: "Agent"` and `aliases: ["Task"]`, and matches
a tool by name or alias; its init event still lists `Task` for older
readers, which is why `Cli.Events.spawning_tools/0` keeps both. Both
names are accepted, so the shipped list uses `Agent`.
No Lagrange test pipeline declares a workspace precondition, so S1
declares one in its test and reads the coder's shipped profile through
it. The API loop offers
no sub-agent tool and leaves `Agent` out with a log line, as it does any
name it cannot run.
