## Why

A product's build agent (planner, then coder and verifier, with the
platform's proof after each coder turn) is too slow, and part of the
time it loses is the platform's, not the agent's. Over the last 30 days
of a product's production (design.md, Evidence):

- **Proof steps failed on a build race, not on the coder's code.** A
  skipped-dependency-check mix task (`agents/FR-354`) that ran beside the
  dev server's code reloader on the same `_build/dev` failed with
  "Waiting for lock on the build directory ... module Iter is not loaded
  and could not be found", three attempts in a row of one run, and a test
  step with a compilation error raised by `UndefinedFunctionError` in
  `Spark.Dsl`. Each such failure costs the coder a turn.
- **The serve step cannot ask a route in Cyrillic.**
  `Lagrange.Hosting.Probe` sent a route written in Cyrillic (the
  contacts page) raw, and Req refused it with
  `{:invalid_request_target, path}`, so a correct application
  failed its proof.
- **Most proof time is cold mix boots.** Per-step p50: test 10.9 s,
  probe 7.5 s, codegen 4.4 s, migrate 4.4 s, seed 4.1 s, audit 3.6 s,
  routes 3.1 s, wiring 2.5 s, compile 2.4 s; each mix step pays about 2 s
  to boot. The coder's `check` tool (the whole proof) is its largest tool
  cost: p50 23.6 s, 184 calls and 9070 s a month.
- **The owner page lists nothing the owner sells.** Verifiers twice
  rejected a build because `/owner` showed only a "Messages" link, not
  the orders and bookings the acceptance criteria asked for there, and no
  generator puts a resource's rows on `/owner`.
- **Faster output and a cheaper repair pass are unmeasured.** Opus 5.5
  offers fast output (up to about 2.5 times the output tokens per second
  at twice the price), and the operator wants to measure coder repair
  attempts on Sonnet 5.5 at low effort against control before adopting
  either; a ladder rung can name only a tier, and the pinned tier is Opus.

## What Changes

- **A raced mix step runs again with the dependency check
  (`agents/FR-548`).** `Lagrange.Hosting.MixCommand.command/2`'s skipped
  form, failing with a build-race signature, removes the fingerprint
  marker and runs the task once with mix's full check; a genuine failure
  still fails, with the rerun's output.
- **The probe percent-encodes a route's path (`sandbox/FR-319`).**
  Failures still name the readable path.
- **A plan cap may grant fast output (`model-access/FR-077`).**
  `Lagrange.ModelAccess.PlanCap` gains `fast_output`, seeded `true` for
  `enterprise` only. A launch whose cap grants it asks for fast output
  when the model offers it on the Anthropic API: the CLI through
  `--settings {"fastMode":true}`, the API backend through `"speed":
  "fast"`, priced at the model's fast rates.
- **A ladder rung may name a model (`agents/FR-549`).** A rung's `model`
  replaces the tier's bound model for that attempt, never above the
  plan cap's tier, so an experiment arm can run coder attempts 2 and up
  on Sonnet 5.5 at low effort. design.md, D4, holds the experiment the
  operator creates.
- **A generator lists a resource's rows on `/owner`
  (`platform/FR-273`).** `mix lagrange_gen.gen.owner_list RESOURCE`
  writes a table of the resource's rows, newest first, on the owner
  area's index page, and the coder's generator menu offers it.
- **A sandbox's mix commands queue per build directory
  (`sandbox/FR-312`, modified).** `Lagrange.Hosting.Script` keys a mix
  command's turn on its `MIX_ENV`, so a test step never waits behind a
  dev server's compile; commands into one build directory still run one
  at a time.
- **A sub-agent's tool call names the call that spawned it
  (`engine/FR-545`, modified).** `Cli.Events.tool_events/1` carries the
  envelope's `parent_tool_use_id`, and a `:tool_call` row writes it, so
  the canvas can show each sub-agent's focus.
- **The build roles may spawn sub-agents by default (`agents/FR-550`).**
  `Agent` joins the shipped built-in tools of every workspace role and
  the catalog's built-in tools.
- **BREAKING: Axonn's canvas cursors leave the web kit.**
  `LagrangeWeb.Shell.Canvas.AgentCursors` and `AgentPresence` move to
  Axonn as `AxonnWeb.Studio.AgentCursors` and `AgentPresence`; the
  transcript keeps its lane tone with a private helper.
- **A warm mix node is designed (design.md, D6),** not built here.

## Non-Goals

- Owner pages that act on rows: `give-the-owner-every-record-it-manages`
  (`platform/FR-242`) holds those.
- Creating the experiment or changing any plan cap in production: the
  operator does that with the definitions in design.md.
- Measuring fast output's effect: the experiment of D4 can carry it as a
  second treatment arm once an enterprise tenant runs.

## Metric

- Proof failures with a build-race signature that reach the coder: 4 in
  30 days, target 0.
- Routes the serve step cannot ask: any route outside ASCII today, target
  none.
- `/owner` verifier rejections for missing rows: 2 in 30 days, target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `agents/FR-548` and `sandbox/FR-319`; modifies
  `sandbox/FR-312`.
- `model-access`: adds `model-access/FR-077`.
- `model-access`: adds `agents/FR-549` and `agents/FR-550`.
- `engine`: modifies `engine/FR-545`.
- `platform`: adds `platform/FR-273`.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/mix_command.ex`,
  `probe.ex`, `script.ex`.
- `packages/lagrange_model_access`: `PlanCap` (one migration), `Seed`,
  `Catalog`, `Cli.Args`, `Cli.Events`, `Api`.
- `packages/lagrange_engine`: `Profiles`, `Profiles.Profile`,
  `Profiles.Loader`, `Profiles.Defaults`, `Roles.Model.ToolCalls`.
- `packages/lagrange_gen`: a new `owner_list` generator, its usage rule
  and its `ops/seams.exs` entry.
- `packages/lagrange_web_kit`: `Shell.Transcript`; removes
  `Shell.Canvas.AgentCursors` and `Shell.Canvas.AgentPresence`.

## Consumers

- Axonn: `apps/axonn/lib/axonn/design/port/tools/generate.ex` lists the
  new generator from lagrange_gen's sources; its proof steps go through
  `MixCommand`, `Probe` and `Script` and change with the pin; its launch
  path reads `Profiles.launch_opts/1`, so fast output reaches an
  enterprise coder with no call change.
  Cost: one migration and the `seed_plan_caps` setup step after the pin
  bump.
  Escape hatch: a plan cap with `fast_output: false` and a ladder without
  `model` keep today's launches.
- Reelsberry, RESHER: `MixCommand`, `Probe` and `Script` only, no call
  change.
  Cost: a raced step now takes one rerun.
  Escape hatch: a command that sets `MIX_ENV` explicitly picks its own
  turn.
