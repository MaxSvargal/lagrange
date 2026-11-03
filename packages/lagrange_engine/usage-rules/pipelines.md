# Pipelines

A pipeline is a module that `use`s `Lagrange.Engine.Flow`. A small
one, with a check and a gate:

```elixir
defmodule MyApp.EchoPipeline do
  use Lagrange.Engine.Flow

  pipeline_name(:echo)

  roles do
    role(:shout, module: MyApp.Roles.Shout, label: "Shouting")
    role(:say, module: MyApp.Roles.Say, label: "Saying")
  end

  artifacts do
    artifact :shouted do
      label("Shouted")
      stored(:inline)
      extract({MyApp.Roles, :shouted})
    end
  end

  checks do
    check(:heard, judges: :shouted, implementation: MyApp.Checks.Heard)
  end

  pipeline do
    stage(:shout, next: {:role, :say}, gate: :echo_ack, produces: [:shouted], after: [:heard])
    stage(:say, next: :complete)
  end

  routes do
    route(:echo, start: :shout)
  end

  gates do
    gate :echo_ack do
      label("Waiting for you to acknowledge the echo")
      as(:buttons)
      action(:approve, label: "Acknowledge", style: :primary)
    end
  end
end
```

## Top level

- `pipeline_name/1`: the name a run records.
- `conversation(false)` for runs that belong to no thread.
- `capacity(stage_cap: n, holds_tenant_slot?: false)` bounds concurrency.

## Roles

- `role name, module:, label:` with `description`, `unnamed_pass`,
  `shared?`, `workspace :writes | :reads` and `run_kind`. `label` is
  required.
- A role with no module yet says why in `not_implemented: "..."`; a stage
  may name the module instead with `implementation:`.
- `pass name` declares a role that runs more than once; a stage names it
  as `stage(role, pass, ...)`.
- `retired_role name, reads_as: role` keeps old rows readable.

## Stages

- `stage role, next: ...` is required. `next` is `{:role, role}`,
  `{:role, role, pass}`, `{:gate, gate}` or `:complete`.
- `gate:` parks the run at a gate once the stage finishes. `asks: MyApp.Ask`
  lets the stage park on a gate of the kind its `kind/0` names; when that gate
  expires the run carries on with what its `assumed/1` answers.
- `preconditions:` and `after:` name checks judged before and after the
  stage.
- `consumes:`, `produces:` and `proposes:` name artifact types. Every type
  a stage consumes must be supplied at admission or produced earlier.
- `executor: :model` (the default) or `{:tool, name}` naming a tool in
  `tools`. A tool stage takes no model option.
- `reply: :text | :schema`, `ladder:` (an effort ladder by name),
  `preflight:`, `effects:`, `guard:`, `opener:`, `salvage:`.
- `retired_stage name, reads_as: stage, label:` replaces a removed stage.

## Artifacts

- `artifact name` with `stored`: `:inline` (default), `:object`,
  `{:record, AshResource}` or `:unrecorded` with `reason`.
- `supplied true` for a type given at admission.
- `durable true` records the artifact in the producing transaction; a
  durable type is never `:object`.
- `extract`, `cast`, `preview`, `diff` and `fingerprint` are
  `{module, function}` hooks; `extract` is called as `(run, stage_or_gate)`.
- `reuse :by_key` only where a repeat cannot differ: inline or object,
  from a deterministic executor, from a stage with no gate, ask, opener or
  after check.
- Never declare a type the engine already declares
  (`Lagrange.Engine.Declaration`).

## Gates

- `gate name` with `label` (required on a registered pipeline), `as`
  (`:modal`, `:inline`, `:choice`, `:buttons`) or `render: Module`,
  `answer: {m, f}` called as `(gate, decision, scope)`, `produces`,
  `expires?`.
- `input name, type` takes any type `Ash.Type.get_type/1` resolves, with
  `constraints`, `default` and `optional?`.
- `choose name, from: {m, f}` reads options from the run as
  `%{id, label, preview}` maps; `many?` for several.
- `action name, label:` with `style` (`:primary`, `:secondary`,
  `:danger`), `inputs` and `effect`: `:resume` (default),
  `{:reruns, role}`, `{:skip_to, stage}` or `:cancel`.
- A gate that asks must declare at least one action.

## Other sections

- `routes`: `route name, start: role | {role, pass}`.
- `causes`: `cause name, label:` for an ending only this pipeline produces.
- `tools`: `tool name, implementation: Module`, `mcp true` to serve it to
  model calls.
- `lifecycle`, `prompt`, `profile` and `observe` each take `module`, a
  module implementing the matching seam behaviour (see
  `lagrange_engine:seams`). `lifecycle` also takes `restore`,
  and `invariants`; `profile` takes
  `layer name, scope: :run | :project | :tenant, after: layer`.
- `model`: `role_options(role, tools: [...], escalation: [...], prompt:
  [...], watch: [...])`, each option under its concern: `tools: [subjects:,
  grants:]`, `escalation: [measured_by:, judges:, escalates_to:]`, `prompt:
  [sections:, draft_keys:, continues_plan:, resumes_role_session:]`, `watch: [suggests_profile:,
  droughts:]`. A flat option, or one under the wrong concern, fails the
  build naming its concern. `Lagrange.Engine.RoleOptions.all/0` lists every
  option with its concern, default,
  meaning and the engine function that reads it;
  `Lagrange.Engine.Explain.pipeline/1` renders a pipeline's roles with the
  readers of what they declare. The list's length is capped by
  `ops/baselines/role_options.ceiling`: fold a new option into an existing
  concern's before raising it.
