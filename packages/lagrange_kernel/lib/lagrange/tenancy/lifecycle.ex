defmodule Lagrange.Tenancy.Lifecycle do
  @moduledoc """
  The steps of a tenant's lifecycle that other contexts join
  (`platform/FR-013`). Each package names its participants under its app env
  `tenant_lifecycle`, gathered from the registered extensions'
  applications; `tenancy do participants [...] end` on the product's definition
  replaces them, and a suite's `:participants` key replaces those. A participant implements the callbacks
  it needs.

  `offboarding` and `offboarded` run inside the action's transaction and may
  refuse; a refusal rolls the action back and its reason reaches the caller.
  A step that runs in an action may also be implemented with a trailing
  keyword list, which carries the action's `:actor`.

  The `export_*` callbacks serve the organization's export
  (`tenancy/FR-031`): `export_recipients/1` and `export_objects/1` are
  gathered from every participant, and the archive's storage callbacks are
  answered by the first participant that implements them.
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

  @doc "Addresses the organization's export is mailed to, captured when the export is queued."
  @callback export_recipients(tenant_id :: String.t()) :: [String.t()]

  @doc "Keys of the organization's stored objects, to copy into the archive."
  @callback export_objects(tenant_id :: String.t()) :: {:ok, [String.t()]} | {:error, term()}

  @doc "Copies one stored object to `path`; `:missing` when the store has no such object."
  @callback export_object(key :: String.t(), path :: Path.t()) ::
              :ok | :missing | {:error, term()}

  @doc "Stores the local file `path` as the export's file `name`."
  @callback put_export(
              tenant_id :: String.t(),
              export_id :: String.t(),
              name :: String.t(),
              path :: Path.t()
            ) ::
              :ok | {:error, term()}

  @doc "Copies the export's file `name` to `path`; `:missing` when it was never stored."
  @callback get_export(
              tenant_id :: String.t(),
              export_id :: String.t(),
              name :: String.t(),
              path :: Path.t()
            ) ::
              :ok | :missing | {:error, term()}

  @doc "A short-lived URL of the export's file `name`."
  @callback export_url(tenant_id :: String.t(), export_id :: String.t(), name :: String.t()) ::
              {:ok, String.t()} | {:error, term()}

  @doc "Removes every file of the export."
  @callback delete_export(tenant_id :: String.t(), export_id :: String.t()) ::
              :ok | {:error, term()}

  @optional_callbacks export_recipients: 1,
                      export_objects: 1,
                      export_object: 2,
                      put_export: 4,
                      get_export: 4,
                      export_url: 3,
                      delete_export: 2,
                      plan: 1,
                      plan_changed: 3,
                      offboarding: 1,
                      offboarding: 2,
                      offboarded: 1,
                      offboarded: 2,
                      offboarding_committed: 1,
                      purge: 1

  @doc "The participants, in order: the product's list, or those the packages name."
  @doc extension_point: [
         id: "platform/FR-013",
         contributors: [:package, :product],
         merge: :single,
         override: [:product],
         tier: :extension,
         contract_test: LagrangeTestKit.ExtensionPointCase,
         since: "1.0"
       ]
  @spec participants() :: [module()]
  def participants do
    Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, [])[:participants] ||
      Lagrange.Config.product_fact([:tenancy], :participants) ||
      Lagrange.Config.gathered(:tenant_lifecycle)
  end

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

  @doc """
  The answer of the first participant that implements `step` with `args`,
  as `{:ok, answer}`, or `:none` when no participant implements it.
  """
  @spec first(atom(), list()) :: {:ok, term()} | :none
  def first(step, args) do
    Enum.find_value(participants(), :none, fn participant ->
      Code.ensure_loaded(participant)

      if function_exported?(participant, step, length(args)),
        do: {:ok, apply(participant, step, args)}
    end)
  end

  @doc "The answers of every participant that implements `step` with `args`, in order."
  @spec collect(atom(), list()) :: [term()]
  def collect(step, args) do
    for participant <- participants(),
        Code.ensure_loaded?(participant),
        function_exported?(participant, step, length(args)),
        do: apply(participant, step, args)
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
