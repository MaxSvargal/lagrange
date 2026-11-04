defmodule Lagrange.Hosting.Workers.GatewayHeartbeat do
  @moduledoc """
  Pings each remote gateway's launcher every 15 seconds (`sandbox/FR-281`,
  design D5). Three misses in a row mark the gateway unavailable, which
  releases its placements and restarts its sandboxes elsewhere. A gateway
  lost this way that answers again is readmitted through its conformance run.
  The job reschedules itself with the miss counts in its args; the cron entry
  only revives it.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_reconcile,
    max_attempts: 1,
    unique: [fields: [:worker, :queue], period: :infinity, states: [:available, :scheduled]]

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Beam.Admission
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Remote

  @every_seconds 15
  @misses_allowed 3

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    misses = beat(Map.get(args, "misses", %{}))
    {:ok, _job} = %{"misses" => misses} |> new(schedule_in: @every_seconds) |> Oban.insert()
    :ok
  end

  @doc """
  One round: pings every remote gateway that is in service or was lost to
  missed heartbeats, and answers the miss counts by gateway id.
  """
  @spec beat(%{String.t() => non_neg_integer()}) :: %{String.t() => non_neg_integer()}
  def beat(misses) do
    Gateway
    |> Ash.Query.filter(
      not is_nil(launch_target) and
        (status in [:available, :draining] or
           (status == :unavailable and unavailable_reason == :heartbeat_lost))
    )
    |> Ash.read!(authorize?: false)
    |> Map.new(fn gateway ->
      {gateway.id, answer(gateway, probe().ping(gateway), Map.get(misses, gateway.id, 0))}
    end)
    |> Map.reject(fn {_id, count} -> count == 0 end)
  end

  @doc false
  @spec ping(Gateway.t()) :: :ok | {:error, term()}
  def ping(%Gateway{launch_target: target}) do
    case Remote.run(target, ["ping"], 5_000) do
      {:ok, "pong" <> _} -> :ok
      {:ok, other} -> {:error, {:unexpected, other}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp answer(%Gateway{status: :unavailable} = gateway, :ok, _missed) do
    case Admission.admit(gateway) do
      {:ok, _gateway} -> 0
      {:error, _refusal} -> 0
    end
  end

  defp answer(_gateway, :ok, _missed), do: 0
  defp answer(%Gateway{status: :unavailable}, {:error, _reason}, missed), do: missed

  defp answer(gateway, {:error, reason}, missed) when missed + 1 >= @misses_allowed do
    Logger.error(
      "hosting: gateway #{gateway.node_name} missed #{@misses_allowed} heartbeats: #{inspect(reason)}"
    )

    gateway
    |> Ash.Changeset.for_update(:mark_unavailable, %{reason: :heartbeat_lost}, authorize?: false)
    |> Ash.update!()

    0
  end

  defp answer(_gateway, {:error, _reason}, missed), do: missed + 1

  defp probe do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, []) |> Keyword.get(:probe, __MODULE__)
  end
end
