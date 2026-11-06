defmodule Lagrange.Engine.Observation do
  @moduledoc """
  The engine's answers to observability (`Lagrange.Engine.Observed`,
  `observability/FR-001`, `observability/FR-002`, `observability/FR-006`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Engine.Observed

  require Ash.Query

  alias Lagrange.Engine.Binding
  alias Lagrange.Engine.Flow
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines

  @impl Lagrange.Engine.Observed
  def flows, do: Enum.map(Pipelines.names(), &flow/1)

  defp flow(name) do
    {:ok, module} = Pipelines.fetch(name)
    table = Pipelines.table!(name)

    %{
      name: name,
      module: module,
      steps: Enum.uniq(table.roles ++ Enum.map(Flow.Info.all_steps(module), & &1.name)),
      checks: Enum.map(Info.checks(module), & &1.name),
      gates: Enum.uniq(table.gates ++ engine_gates()),
      tools: Enum.map(Info.tools(module), & &1.name),
      slos: slos(module)
    }
  end

  defp slos(module) do
    if Flow.Observability in Spark.extensions(module),
      do: Flow.Observability.slos(module),
      else: []
  end

  defp engine_gates,
    do: Pipelines.declarations() |> List.last() |> Info.gates() |> Enum.map(& &1.name)

  @impl Lagrange.Engine.Observed
  def ports do
    configured = Lagrange.Engine.Config.all()
    for port <- Binding.ports(), do: {port, configured[port]}
  end

  @impl Lagrange.Engine.Observed
  def stuck_runs(cutoff) do
    Lagrange.Engine.Run
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(updated_at < ^cutoff)
    |> Ash.count!(authorize?: false)
  end

  @impl Lagrange.Engine.Observed
  def failed_compensations(since) do
    Lagrange.Engine.RunEvent
    |> Ash.Query.filter(kind == :compensation_failed and inserted_at >= ^since)
    |> Ash.count!(authorize?: false)
  end

  @impl Lagrange.Engine.Observed
  def step(stage_ref) do
    with {:ok, _uuid} <- Ecto.UUID.cast(stage_ref),
         {:ok, stage} <- Lagrange.Engine.get_stage(stage_ref, load: [:run], authorize?: false),
         %{pipeline: flow} when is_atom(flow) <- stage.run do
      {flow, stage.role}
    else
      _missing -> nil
    end
  end
end
