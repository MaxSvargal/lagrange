defmodule Axonn.Engine.Pipeline.Stage do
  @moduledoc """
  One stage of the pipeline, declared once.

  A stage says what follows it, which gate (if any) it parks on instead of
  handing off, and what must hold before it runs. A pipeline's stages are a
  list of these rows, so a role's behaviour is one row rather than index
  arithmetic plus per-role clauses that would have to agree.
  """

  @typedoc """
  Where a finished stage sends the run.

  ⚠️ `{:loop_back, role, bound}` is the repair round trip and is not written
  into any row: the bound is configuration, read by the engine when the edge
  is built.

  `{:role, role, pass}` names one pass of a role that runs more than once
  (`agents/FR-268`: the planner's `:brief` and `:settle`).
  """
  @type edge ::
          {:role, atom()}
          | {:role, atom(), atom()}
          | :complete
          | {:gate, atom()}
          | {:loop_back, atom(), pos_integer()}

  @typedoc """
  A hook the engine runs without knowing what it does.

  `{module, function}`, invoked by the engine as
  `module.function(run, role, scope)` before the stage row exists and before
  any agent is invoked. It answers `:ok`, or `{:refuse, cause, reason}` — the
  run is failed with `cause` and the job cancelled with `reason`.

  The engine cannot tell one hook from another: how a hook's failure is treated
  is expressed in what it *returns*, not in a clause naming its role.
  """
  @type preflight :: {module(), atom()}

  @typedoc """
  Whether this stage's gate may open, asked of the module that owns the fact.

  `{module, function}`, invoked as `module.function(run, scope)`, answering
  `:open`, `{:terminate, cause}`, or `{:settle, {module, function, args}}`.
  A gate is not always a question worth asking: `{:settle, mfa}` opens the
  gate and then answers it with `apply(module, function, args)`, as when a
  briefing the same person already confirmed earlier in the conversation is
  not asked again.
  """
  @type guard :: {module(), atom()}

  @typedoc """
  Who opens this stage's gate, when it is not the engine's own opener. `nil`
  when the stage declares none.

  `{module, function}`, invoked as `module.function(stage, opts)` and
  answering `{:ok, gate}` or `{:error, reason}`, for a decision with one
  writer that may also close it at once.
  """
  @type opener :: {module(), atom()}

  @typedoc """
  Whether a FAILED stage still leaves the run something to decide.

  `{module, function}`, invoked as `module.function(run, scope)` when the
  stage ends in anything but `:ok`, answering a boolean. `true` opens the
  stage's `gate:` as though it had finished, through the same `guard:`;
  `false` fails the run exactly as a stage without a salvage does. The stage's
  own failure is still recorded on its `:stage_finished` event.
  """
  @type salvage :: {module(), atom()}

  @typedoc """
  What the platform does with a stage's finished output, called as
  `module.function(run, stage)` once the stage finished `:ok` and before
  anything follows it. An effect never gates: whatever it answers, the run
  moves on, so an effect records what it could not do rather than failing.
  """
  @type effect :: {module(), atom()}

  @typedoc """
  A question the stage may park on after it finishes, named by the module
  that owns it: `kind/0` is the gate it opens, `ask?/1` whether this
  finished stage asks, and `assumed/1` the decision an expired gate
  resumes with. Deciding resumes the same pass, not its successor.
  """
  @type asks :: module()

  @type t :: %__MODULE__{
          role: atom(),
          pass: atom() | nil,
          next: edge(),
          preconditions: [atom()],
          preflight: [preflight()],
          gate: atom() | nil,
          asks: module() | nil,
          guard: guard() | nil,
          opener: opener() | nil,
          salvage: salvage() | nil,
          after: [atom()],
          effects: [effect()],
          reply: reply(),
          executor: executor(),
          consumes: [atom()],
          produces: [atom()],
          proposes: [atom()],
          ladder: atom() | nil
        }

  @typedoc """
  How the stage's role replies (`agents/FR-281`): `:text`, JSON written as
  text against the contract in the prompt, or `:schema`, the contract's
  JSON Schema enforced by the harness and the reply read from its
  structured output.
  """
  @type reply :: :text | :schema

  @typedoc "What runs the stage's body (`agents/FR-414`): the model harness or a declared tool."
  @type executor :: :model | {:tool, atom()}

  # `pass:` tells two rows of one role apart (`agents/FR-268`); `nil` for a
  # role with one row.
  defstruct [
    :role,
    :pass,
    :next,
    :gate,
    :asks,
    :guard,
    :opener,
    :salvage,
    :ladder,
    after: [],
    reply: :text,
    executor: :model,
    preconditions: [],
    preflight: [],
    effects: [],
    consumes: [],
    produces: [],
    proposes: []
  ]
end
