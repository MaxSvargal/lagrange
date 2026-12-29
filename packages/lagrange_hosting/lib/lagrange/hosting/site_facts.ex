defmodule Lagrange.Hosting.SiteFacts do
  @moduledoc """
  What an owner is shown about an environment's site: its sandbox's records of the last seven days, newest
  first, the share of that time it answered while meant to serve, and its
  memory peak of the last day against its reservation; the site's status
  derived from them; and each gateway's sandboxes for the operators.
  """
  require Ash.Query

  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.SandboxSample
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.StandIn
  alias Lagrange.Storage.Repository

  @window_days 7
  @failed "application_failed"
  @minimum_seconds 86_400
  @peak_hours 24
  @mib 1024 * 1024

  @type status ::
          :asleep
          | :starting
          | :not_published
          | :serving
          | {:restarting, pos_integer(), String.t()}
          | {:down, DateTime.t(), String.t()}
          | nil

  @type t :: %{
          records: [struct()],
          uptime: float() | nil,
          peak_mb: non_neg_integer() | nil,
          limit_mb: pos_integer() | nil,
          open_merge: %{commit: String.t(), paths: [String.t()]} | nil
        }

  @doc "The facts for `environment_id`. Unauthorized: the caller checks the environment."
  @spec read(String.t(), DateTime.t()) :: t()
  def read(environment_id, now \\ DateTime.utc_now()) do
    case Lagrange.Hosting.Interface.sandbox_for_environment(environment_id) do
      {:ok, sandbox} ->
        since = DateTime.add(now, -@window_days, :day)

        records =
          Lagrange.Hosting.recent_for_sandbox!(sandbox.id, since, authorize?: false) ++
            latest_before(sandbox.id, since)

        %{
          records: records,
          uptime: uptime(Enum.reverse(records), now),
          peak_mb: peak_mb(environment_id, now),
          limit_mb: limit_mb(sandbox.id),
          open_merge: open_merge(sandbox)
        }

      {:error, _none} ->
        %{records: [], uptime: nil, peak_mb: nil, limit_mb: nil, open_merge: nil}
    end
  end

  @doc """
  The share of the seven days before `now` that the site answered while its
  sandbox ran, from `records` oldest first; `nil` under one day of readings.
  """
  @spec uptime([struct()], DateTime.t()) :: float() | nil
  def uptime([first | _] = records, now) do
    since = DateTime.add(now, -@window_days, :day)

    if DateTime.diff(now, first.occurred_at) < @minimum_seconds do
      nil
    else
      {meant, down, _state} =
        Enum.reduce(records ++ [%{occurred_at: now, end?: true}], {0, 0, nil}, fn record,
                                                                                  {meant, down,
                                                                                   state} ->
          {meant, down} = elapse(state, record.occurred_at, since, meant, down)
          {meant, down, transition(state, record)}
        end)

      if meant >= @minimum_seconds, do: 1 - down / meant
    end
  end

  def uptime([], _now), do: nil

  @doc """
  The status of a site whose sandbox is in `sandbox_state`, of an environment
  in `availability_mode`, from its `records` newest first; `nil` where the
  sandbox state says it all. A failing status carries the latest failure's
  detail.
  """
  @spec status(atom() | nil, atom(), [map()]) :: status()
  def status(:stopped, :on_demand, _records), do: :asleep
  def status(:starting, _mode, _records), do: :starting

  def status(:running, _mode, records) do
    case Enum.find(records, &application?/1) do
      %{failure_detail: "nothing_to_start"} -> :not_published
      %{failure_detail: @failed <> _} = latest -> failing(records, latest)
      _started_or_none -> :serving
    end
  end

  def status(_sandbox_state, _mode, _records), do: nil

  @doc """
  The sandboxes placed on `gateway_id`, each with its reservation, its peak of
  the last day, its status and its newest record; down, then restarting, first.
  """
  @spec for_gateway(String.t(), DateTime.t()) :: [map()]
  def for_gateway(gateway_id, now \\ DateTime.utc_now()) do
    Placement
    |> Ash.Query.filter(gateway_id == ^gateway_id and active == true)
    |> Ash.read!(authorize?: false)
    |> Enum.flat_map(&placed(&1, now))
    |> Enum.sort_by(&rank(&1.status))
  end

  defp placed(placement, now) do
    case Ash.get(Lagrange.Hosting.SandboxRecord, placement.sandbox_id, authorize?: false) do
      {:ok, sandbox} ->
        records =
          Lagrange.Hosting.recent_for_sandbox!(
            sandbox.id,
            DateTime.add(now, -@window_days, :day),
            authorize?: false
          )

        mode = availability_mode(sandbox.environment_ref)

        [
          %{
            sandbox: sandbox,
            reserved_mb: placement.memory_mb,
            peak_mb: peak_mb(sandbox.environment_ref, now),
            status: status(sandbox.state, mode, records),
            latest: List.first(records)
          }
        ]

      {:error, _gone} ->
        []
    end
  end

  defp availability_mode(environment_id) do
    case Lagrange.Hosting.get_environment(environment_id, authorize?: false) do
      {:ok, environment} -> environment.availability_mode
      {:error, _gone} -> nil
    end
  end

  defp rank({:down, _since, _detail}), do: 0
  defp rank({:restarting, _count, _detail}), do: 1
  defp rank(_status), do: 2

  defp application?(%{failure_detail: detail}) when is_binary(detail),
    do:
      String.starts_with?(detail, @failed) or
        detail in ["application_start", "nothing_to_start", "outage_resolved"]

  defp application?(_record), do: false

  defp failing(records, latest) do
    outage =
      Enum.take_while(
        records,
        &(&1.failure_detail not in ["application_start", "outage_resolved"])
      )

    failures = Enum.filter(outage, &String.starts_with?(&1.failure_detail || "", @failed))

    if Enum.any?(outage, &(&1.failure_detail == "outage_notified")),
      do: {:down, List.last(failures).occurred_at, latest.failure_detail},
      else: {:restarting, length(failures), latest.failure_detail}
  end

  @doc "Tells the open panes of `record`'s organization that its site's records changed."
  @spec changed(struct()) :: :ok
  def changed(record) do
    Phoenix.PubSub.broadcast(
      Lagrange.Platform.Config.pubsub(),
      Lagrange.Hosting.topic(record.owner_ref),
      {:site_status, record.environment_ref}
    )
  end

  defp elapse(nil, _until, _since, meant, down), do: {meant, down}

  defp elapse({serving?, down?, from}, until, since, meant, down) do
    seconds = max(DateTime.diff(until, latest(from, since)), 0)
    meant = if serving?, do: meant + seconds, else: meant
    down = if serving? and down?, do: down + seconds, else: down
    {meant, down}
  end

  defp latest(a, b), do: if(DateTime.compare(a, b) == :gt, do: a, else: b)

  defp transition(state, %{end?: true}), do: state

  defp transition(state, record) do
    {serving?, down?} =
      case state do
        nil -> {false, false}
        {serving?, down?, _from} -> {serving?, down?}
      end

    {serving?, down?} = next(serving?, down?, record)
    {serving?, down?, record.occurred_at}
  end

  defp next(_serving?, _down?, %{action: action}) when action in [:stop, :destroy],
    do: {false, false}

  defp next(_serving?, down?, %{action: action, result: :success, failure_detail: nil})
       when action in [:provision, :start],
       do: {true, down?}

  defp next(serving?, down?, %{failure_detail: detail}) when is_binary(detail) do
    cond do
      String.starts_with?(detail, @failed) -> {true, true}
      detail in ["application_start", "outage_resolved"] -> {true, false}
      true -> {serving?, down?}
    end
  end

  defp next(serving?, down?, _record), do: {serving?, down?}

  defp latest_before(sandbox_id, since) do
    OperationRecord
    |> Ash.Query.filter(sandbox_ref == ^sandbox_id and occurred_at < ^since)
    |> Ash.Query.sort(occurred_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!(authorize?: false)
  end

  defp peak_mb(environment_id, now) do
    SandboxSample
    |> Ash.Query.for_read(
      :since,
      %{environment_id: environment_id, since: DateTime.add(now, -@peak_hours, :hour)},
      authorize?: false
    )
    |> Ash.max!(:peak_bytes, authorize?: false)
    |> case do
      nil -> nil
      bytes -> div(bytes, @mib)
    end
  end

  defp open_merge(sandbox) do
    if commit = StandIn.standing(sandbox),
      do: %{commit: commit, paths: Repository.conflicts(sandbox.workspace_path)}
  end

  defp limit_mb(sandbox_id) do
    Placement
    |> Ash.Query.filter(sandbox_id == ^sandbox_id and active == true)
    |> Ash.Query.select([:memory_mb])
    |> Ash.Query.limit(1)
    |> Ash.read!(authorize?: false)
    |> case do
      [%{memory_mb: mb}] -> mb
      [] -> nil
    end
  end
end
