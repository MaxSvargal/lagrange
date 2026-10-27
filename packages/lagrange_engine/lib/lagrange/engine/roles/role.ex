defmodule Lagrange.Engine.Roles.Role do
  @moduledoc """
  What every agent role implements: a plan, a check of that plan against its
  inputs, an execution that runs only after a passing check, and the
  decision a stage takes on one model reply. The callbacks are pure. `context` is the engine's role context: the run, the
  stage and the scope.
  """
  @moduledoc tier: :extension

  @type verdict :: :passed | :failed
  @type refusal ::
          :plan_missing
          | :self_check_missing
          | :self_check_failed
          | :invocation_in_flight

  @typedoc """
  What a decision reads beside the reply: the phase, the stage's pass, input
  and plan, and what the stage read for it (`known`).
  """
  @type decision_input :: %{
          phase: :plan | :execute,
          pass: atom() | nil,
          input: map(),
          plan: map(),
          known: map()
        }

  @type decision :: {:ok, map()} | {:reask, map()} | {:error, atom(), map()}

  @doc "The pipeline role this module implements."
  @callback role() :: atom()

  @doc "The stage-input paths this role reads, such as `handoff.output.steps` (`agents/FR-278`)."
  @callback reads() :: [String.t()]

  @doc "The role's job in a few words, such as `build plan: how to change the code`."
  @callback job() :: String.t()

  @doc """
  Produces the role's plan for its own work, before any of that work happens.

  Receives the stage's recorded `input` -- never its predecessor's `output`:
  the handoff is stored on the successor.
  """
  @callback plan(input :: map(), context :: struct()) ::
              {:ok, map()} | {:refused, refusal()} | {:error, term()}

  @doc """
  Checks the plan against the inputs and records the outcome.

  Returns a verdict **and** a detail map. The detail is not optional: a
  `:failed` with no reason is a run a person has to reproduce to understand.
  """
  @callback self_check(plan :: map(), input :: map(), context :: struct()) ::
              {:ok, verdict(), map()}

  @doc """
  Does the role's work. Called only after a `:passed` self-check.

  A failure returns a **declared cause** rather than free text, so the closed
  set survives contact with the roles.
  """
  @callback execute(plan :: map(), input :: map(), context :: struct()) ::
              {:ok, map()} | {:refused, refusal()} | {:error, atom(), map()}

  @doc """
  What one parsed reply means (`agents/FR-474`): the stage's output, a
  re-ask with its detail, or a declared failure. Pure, so the stage and a
  test call the same function on the same reply.
  """
  @callback decide(reply :: map(), input :: decision_input()) :: decision()
end
