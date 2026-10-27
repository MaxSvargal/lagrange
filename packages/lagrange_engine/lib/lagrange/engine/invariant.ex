defmodule Lagrange.Engine.Invariant do
  @moduledoc """
  One rule that spans records no single update sees together
  (`agents/FR-265`): a run, its decision, its design phase, its items.

  A rule names its subjects, checks one, and repairs it when it has a safe
  repair. A pipeline lists its rules under `lifecycle invariants`; the engine
  runs them and records a broken one as a wall of kind `:invariant`.

  A repair is an ordinary transition through the record's single writer,
  never a write of its own, so the repaired state is itself checked.
  """
  @moduledoc tier: :extension

  @typedoc "Where to look: one tenant's live work, or one run's."
  @type scope :: {:tenant, String.t()} | {:run, String.t()}

  @typedoc "What one check is about. Always names the run a wall goes on."
  @type subject :: %{required(:run_id) => String.t(), optional(atom()) => term()}

  @doc "The rule's stable code: never renamed, never reused."
  @callback code() :: atom()

  @doc "The subjects to check in `scope`."
  @callback subjects(scope()) :: [subject()]

  @doc "`:ok` when the rule holds for `subject`, or the facts that broke it."
  @callback check(subject()) :: :ok | {:broken, map()}

  @doc """
  Repairs `subject`, broken by `facts`: `:ok` when repaired, `:none` when
  the rule has no safe repair and only reports, or why the repair failed.
  """
  @callback repair(subject(), facts :: map()) :: :ok | :none | {:error, term()}
end
