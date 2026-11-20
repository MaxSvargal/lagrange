defmodule Lagrange.Hosting.Workers.SampleGateways do
  @moduledoc """
  Every five minutes, records each reachable gateway's sandbox-slice memory
  and each running sandbox's peak, and prunes readings older than 15 days
  (`deployment/FR-035`, `sandbox/FR-287`), then starts again the evicted
  production sandboxes that fit (`sandbox/FR-336`). A gateway or sandbox that
  cannot be read this round is skipped and logged.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_reconcile, max_attempts: 1, unique: [period: 120]

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Beam.Eviction
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.GatewaySample
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.SandboxSample
  alias Lagrange.Hosting.Beam.Slice
  alias Lagrange.Hosting.SandboxRecord

  @mib 1024 * 1024

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    Gateway
    |> Ash.Query.filter(status != :unavailable)
    |> Ash.read!(authorize?: false)
    |> Enum.each(&sample/1)

    _queued = Eviction.rewarm()
    :ok
  end

  @doc """
  Records one reading of `gateway`'s slice, follows its total to the slice's
  throttle line or limit, records each running sandbox's peak and fits its
  placement to its readings (`sandbox/FR-287`).
  """
  @spec sample(Gateway.t()) :: :ok
  def sample(gateway) do
    with {:ok, reading} <- Slice.read(gateway),
         {:ok, _sample} <-
           GatewaySample
           |> Ash.Changeset.for_create(
             :record,
             reading
             |> Map.take([:current_bytes, :cap_bytes])
             |> Map.put(:gateway_id, gateway.id),
             authorize?: false
           )
           |> Ash.create() do
      follow_slice(gateway, reading)
    else
      {:error, reason} ->
        Logger.warning(
          "hosting: gateway #{gateway.node_name} was not sampled: #{inspect(reason)}"
        )
    end

    sample_sandboxes(gateway)
  end

  defp follow_slice(gateway, reading) do
    total_mb = div(Slice.total_bytes(reading), @mib)

    if total_mb > 0 and total_mb != gateway.memory_total_mb do
      Placements.set_total(gateway, total_mb)
    end

    :ok
  end

  defp sample_sandboxes(gateway) do
    placements =
      Placement
      |> Ash.Query.filter(gateway_id == ^gateway.id and active == true)
      |> Ash.Query.load(:gateway)
      |> Ash.read!(authorize?: false)

    environments = environments(Enum.map(placements, & &1.sandbox_id))

    for placement <- placements,
        {environment_id, cap_mb} <- List.wrap(environments[placement.sandbox_id]) do
      case Slice.read_peak(gateway, placement.sandbox_id) do
        {:ok, peak_bytes} ->
          record(environment_id, peak_bytes)
          Placements.refit(placement, environment_id, cap_mb, ceil(peak_bytes / @mib))

        {:error, reason} ->
          Logger.warning(
            "hosting: sandbox #{placement.sandbox_id} was not sampled: #{inspect(reason)}"
          )
      end
    end

    :ok
  end

  defp record(environment_id, peak_bytes) do
    SandboxSample
    |> Ash.Changeset.for_create(
      :record,
      %{environment_id: environment_id, peak_bytes: peak_bytes},
      authorize?: false
    )
    |> Ash.create!()
  end

  defp environments([]), do: %{}

  defp environments(sandbox_ids) do
    SandboxRecord
    |> Ash.Query.filter(id in ^sandbox_ids and state == :running)
    |> Ash.Query.select([:id, :environment_ref, :memory_limit_mb])
    |> Ash.read!(authorize?: false)
    |> Enum.flat_map(fn record ->
      case Ecto.UUID.cast(record.environment_ref) do
        {:ok, uuid} -> [{to_string(record.id), {uuid, record.memory_limit_mb}}]
        :error -> []
      end
    end)
    |> Map.new()
  end
end
