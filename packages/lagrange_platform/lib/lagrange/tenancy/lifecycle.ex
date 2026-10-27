defmodule Lagrange.Tenancy.Lifecycle do
  @moduledoc """
  The steps of a tenant's lifecycle that other contexts join
  (`platform/FR-013`). Participants are listed, in order, under
  `config :lagrange_platform, Lagrange.Tenancy.Lifecycle, participants: [...]` and
  implement the callbacks they need.

  `offboarding` and `offboarded` run inside the action's transaction and may
  refuse; a refusal rolls the action back and its reason reaches the caller.
  A step that runs in an action may also be implemented with a trailing
  keyword list, which carries the action's `:actor`.
  """
  @moduledoc tier: :extension

  @type tenant :: Lagrange.Tenancy.Tenant.t()
  @type refusal :: {:refuse, String.t()}
  @type opts :: [actor: term()]

  @doc "The tenant's plan: the first participant answering `{:ok, plan}` decides."
  @callback plan(tenant) :: {:ok, atom()} | :none

  @doc "The plan was set; `from` and `to` are equal when it was re-derived unchanged."
  @callback plan_changed(tenant, from :: atom(), to :: atom()) :: :ok | {:error, term()}

  @doc "The tenant enters `offboarding`."
  @callback offboarding(tenant) :: :ok | refusal | {:error, term()}
  @callback offboarding(tenant, opts) :: :ok | refusal | {:error, term()}

  @doc "The tenant row is about to be destroyed by `finalize_offboarding`."
  @callback offboarded(tenant) :: :ok | refusal | {:error, term()}
  @callback offboarded(tenant, opts) :: :ok | refusal | {:error, term()}

  @doc "`finalize_offboarding` committed."
  @callback offboarding_committed(tenant_id :: String.t()) :: :ok

  @doc "The tenant's content is purged, after its row is deleted."
  @callback purge(tenant_id :: String.t()) :: :ok | {:error, term()}

  @optional_callbacks plan: 1,
                      plan_changed: 3,
                      offboarding: 1,
                      offboarding: 2,
                      offboarded: 1,
                      offboarded: 2,
                      offboarding_committed: 1,
                      purge: 1

  @doc "The configured participants, in order."
  @spec participants() :: [module()]
  def participants, do: Lagrange.Config.get_env(:lagrange_platform, __MODULE__, [])[:participants] || []

  @doc """
  Runs `step` with `args` on every participant that implements it, in order,
  stopping at the first answer other than `:ok`. A participant implementing
  the step with one more argument also receives `opts`.
  """
  @spec run(atom(), list(), opts) :: :ok | refusal | {:error, term()}
  def run(step, args, opts \\ []) do
    Enum.reduce_while(participants(), :ok, fn participant, :ok ->
      case call(participant, step, args, opts) do
        :ok -> {:cont, :ok}
        other -> {:halt, other}
      end
    end)
  end

  defp call(participant, step, args, opts) do
    Code.ensure_loaded(participant)

    cond do
      function_exported?(participant, step, length(args) + 1) ->
        apply(participant, step, args ++ [opts])

      function_exported?(participant, step, length(args)) ->
        apply(participant, step, args)

      true ->
        :ok
    end
  end

  @doc "The plan the first participant answering `plan/1` gives, or `:none`."
  @spec plan(tenant) :: {:ok, atom()} | :none
  def plan(tenant) do
    Enum.find_value(participants(), :none, fn participant ->
      Code.ensure_loaded(participant)

      with true <- function_exported?(participant, :plan, 1),
           {:ok, plan} <- participant.plan(tenant) do
        {:ok, plan}
      else
        _none -> nil
      end
    end)
  end
end
