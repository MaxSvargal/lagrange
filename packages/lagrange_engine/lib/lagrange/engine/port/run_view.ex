defmodule Lagrange.Engine.Port.RunView do
  @moduledoc """
  What a consumer of the port is told about a run.

  Not `%Lagrange.Engine.Run{}`: the resource struct would make every attribute
  added to `Run` part of Studio's interface, and the fake would have to fabricate structs that look like
  loaded records. A view is plainly not a record.

  `terminal_cause` is `nil` in progress and set for every terminal run. Both it and
  `state` are carried: the state says *how* a run ended, the cause *why*.

  `route` is the run's route (`agents/FR-282`), and `not_run` the roles it
  does not run (`Lagrange.Engine.Routes.not_run/2`).
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Run

  @enforce_keys [:id, :thread_id, :instruction, :state, :starting_stage]
  defstruct [
    :id,
    :thread_id,
    :instruction,
    :state,
    :starting_stage,
    :current_stage,
    :failed_stage,
    :terminal_cause,
    :admitted_at,
    :started_at,
    :terminated_at,
    :route,
    not_run: []
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          thread_id: String.t(),
          instruction: String.t(),
          state: atom(),
          starting_stage: atom(),
          current_stage: atom() | nil,
          failed_stage: atom() | nil,
          terminal_cause: atom() | nil,
          admitted_at: DateTime.t() | nil,
          started_at: DateTime.t() | nil,
          terminated_at: DateTime.t() | nil,
          route: atom() | nil,
          not_run: [atom()]
        }

  @terminal_states [:completed, :failed, :cancelled, :expired]

  @doc "The four states a run can end in."
  @spec terminal_states() :: [atom()]
  def terminal_states, do: @terminal_states

  @doc "Whether this run has ended."
  @spec terminal?(t()) :: boolean()
  def terminal?(%__MODULE__{state: state}), do: state in @terminal_states

  @fields [
    :id,
    :thread_id,
    :instruction,
    :state,
    :starting_stage,
    :current_stage,
    :failed_stage,
    :terminal_cause,
    :admitted_at,
    :started_at,
    :terminated_at,
    :route
  ]

  @doc """
  The `Run` attributes `from_run/1` reads: the select of a read that only
  answers with views.
  """
  @spec fields() :: [atom()]
  def fields, do: [:route_facts | @fields]

  @doc "Projects a persisted run onto the view the port promises."
  @spec from_run(Run.t()) :: t()
  def from_run(%Run{} = run) do
    run
    |> Map.take(@fields)
    |> Map.put(:not_run, Lagrange.Engine.Routes.not_run(run.route, run.route_facts))
    |> then(&struct!(__MODULE__, &1))
  end
end
