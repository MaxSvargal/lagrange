defmodule Axonn.Engine.Roles.Role do
  @moduledoc """
  What every agent role implements (`agents/FR-440`): its name, what it
  reads, and three pure steps, plan, self-check and execute, run in that
  order. Each step receives the engine's role context struct.
  """

  @type verdict :: :passed | :failed
  @type refusal ::
          :plan_missing
          | :self_check_missing
          | :self_check_failed
          | :invocation_in_flight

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

  A failure returns a **terminal cause** rather than free text, so the closed
  set survives contact with the roles.
  """
  @callback execute(plan :: map(), input :: map(), context :: struct()) ::
              {:ok, map()} | {:refused, refusal()} | {:error, atom(), map()}
end
