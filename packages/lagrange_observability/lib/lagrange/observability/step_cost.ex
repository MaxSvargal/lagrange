defmodule Lagrange.Observability.StepCost do
  @moduledoc """
  Step cost (`observability/FR-001`): turns the metering ledger's
  `[:lagrange, :metering, :priced]` into
  `[:lagrange, :flow, flow, :step, step, :cost]` with `usd`. The flow and step
  come from the record's `stage_ref` through one cached read of the stage.
  """
  @moduledoc tier: :internal

  require Logger

  @table __MODULE__
  @handler "lagrange-observability-step-cost"
  @cache_limit 10_000

  @doc "Owns the stage cache; called from `Lagrange.Observability.Supervisor`."
  @spec init_cache() :: :ok
  def init_cache do
    if :ets.whereis(@table) == :undefined,
      do: :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])

    :ok
  end

  @doc "Attaches the handler to the ledger's priced event."
  @spec attach() :: :ok | {:error, :already_exists}
  def attach,
    do:
      :telemetry.attach(
        @handler,
        [:lagrange, :metering, :priced],
        &__MODULE__.handle_event/4,
        nil
      )

  @doc false
  def handle_event(_event, %{usd: usd}, %{stage_ref: stage_ref} = metadata, _config)
      when is_number(usd) do
    case step(stage_ref) do
      {flow, step} ->
        :telemetry.execute(
          [:lagrange, :flow, flow, :step, step, :cost],
          %{usd: usd},
          Lagrange.Resource.Span.metadata(%{
            flow: flow,
            step: step,
            stage_id: stage_ref,
            run_id: metadata[:run_ref],
            model: model(metadata[:model_ref])
          })
        )

      nil ->
        :ok
    end
  rescue
    error -> Logger.warning("step cost was not emitted: #{Exception.message(error)}")
  end

  def handle_event(_event, _measurements, _metadata, _config), do: :ok

  @doc "The `{flow, step}` a stage ran, or `nil`."
  @spec step(String.t() | nil) :: {atom(), atom()} | nil
  def step(stage_ref) when is_binary(stage_ref) do
    case cached(stage_ref) do
      {:ok, found} -> found
      :miss -> stage_ref |> read() |> cache(stage_ref)
    end
  end

  def step(_stage_ref), do: nil

  defp read(stage_ref), do: Lagrange.Observability.engine(:step, [stage_ref], nil)

  defp cached(stage_ref) do
    case :ets.whereis(@table) != :undefined and :ets.lookup(@table, stage_ref) do
      [{^stage_ref, found}] -> {:ok, found}
      _miss -> :miss
    end
  end

  defp cache(nil, _stage_ref), do: nil

  defp cache(found, stage_ref) do
    if :ets.whereis(@table) != :undefined do
      if :ets.info(@table, :size) >= @cache_limit, do: :ets.delete_all_objects(@table)
      :ets.insert(@table, {stage_ref, found})
    end

    found
  end

  defp model(model_ref) when is_binary(model_ref) do
    String.to_existing_atom(model_ref)
  rescue
    ArgumentError -> :other
  end

  defp model(_model_ref), do: nil
end
