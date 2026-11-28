defmodule Lagrange.Hosting.Wakes do
  @moduledoc """
  Each wake's duration, from the cold start a request queued to the
  application's first answer, and the p50 and p95 of the last 7 days against
  the 25 s webhook bound (`sandbox/FR-333`, `sandbox/FR-349`).
  """
  @moduledoc tier: :internal
  require Ash.Query

  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.OperationRecord

  @bound_ms 25_000
  @window_days 7
  @atoms Map.new(~w(visitor owed warm none start_gate)a, &{to_string(&1), &1})

  @type wake :: %{String.t() => String.t()}
  @type summary :: %{
          count: non_neg_integer(),
          p50_ms: non_neg_integer() | nil,
          p95_ms: non_neg_integer() | nil,
          under_bound?: boolean() | nil
        }

  @doc "What a start carries of the cold start `job` that woke it."
  @spec from_job(Oban.Job.t()) :: wake()
  def from_job(%Oban.Job{args: args, inserted_at: inserted_at, attempt: attempt}) do
    %{
      "since" => DateTime.to_iso8601(inserted_at || DateTime.utc_now()),
      "cause" => cause(args),
      "waited" => waited(attempt)
    }
  end

  @doc "Emits `[:lagrange, :hosting, :wake, :sandbox_running]` for `environment_id`."
  @spec sandbox_running(String.t(), wake()) :: :ok
  def sandbox_running(environment_id, wake) do
    :telemetry.execute(
      [:lagrange, :hosting, :wake, :sandbox_running],
      %{duration_ms: since(wake)},
      metadata(environment_id, wake)
    )
  end

  @doc """
  Emits `[:lagrange, :hosting, :wake, :ready]` and records the wake's
  duration once `record`'s application answers; `nil` is a start no request
  woke.
  """
  @spec ready(struct(), wake() | nil, pos_integer()) :: :ok
  def ready(record, wake, attempt \\ 1)
  def ready(_record, nil, _attempt), do: :ok

  def ready(record, wake, attempt) do
    wake = if attempt > 1, do: %{wake | "waited" => waited(attempt)}, else: wake
    duration_ms = since(wake)

    :telemetry.execute(
      [:lagrange, :hosting, :wake, :ready],
      %{duration_ms: duration_ms},
      metadata(record.environment_ref, wake)
    )

    OperationLog.record(
      :start,
      %{
        owner_ref: record.owner_ref,
        environment_ref: record.environment_ref,
        sandbox_ref: record.id,
        duration_ms: duration_ms,
        occurred_at: DateTime.utc_now(),
        failure_detail: "wake:" <> wake["cause"]
      },
      :ok,
      & &1
    )
  end

  @doc "The p50 and p95 of the wakes recorded in the 7 days before `now`."
  @spec summary(DateTime.t()) :: summary()
  def summary(now \\ DateTime.utc_now()) do
    from = DateTime.add(now, -@window_days, :day)

    OperationRecord
    |> Ash.Query.filter(
      action == :start and like(failure_detail, "wake:%") and occurred_at >= ^from and
        occurred_at <= ^now
    )
    |> Ash.Query.select([:duration_ms])
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.duration_ms)
    |> Enum.reject(&is_nil/1)
    |> of()
  end

  @doc "The host status line of `summary/1`."
  @spec line(summary()) :: String.t()
  def line(%{count: 0}), do: "wakes: none in #{@window_days} days"

  def line(%{count: count, p50_ms: p50, p95_ms: p95, under_bound?: under?}) do
    verdict = if under?, do: "under", else: "over"

    "wakes: p50 #{seconds(p50)} s, p95 #{seconds(p95)} s over #{count} in #{@window_days} days, " <>
      "#{verdict} the #{div(@bound_ms, 1_000)} s bound"
  end

  @doc false
  @spec of([non_neg_integer()]) :: summary()
  def of([]), do: %{count: 0, p50_ms: nil, p95_ms: nil, under_bound?: nil}

  def of(durations) do
    sorted = Enum.sort(durations)
    p95 = rank(sorted, 0.95)

    %{
      count: length(sorted),
      p50_ms: rank(sorted, 0.5),
      p95_ms: p95,
      under_bound?: p95 < @bound_ms
    }
  end

  defp rank(sorted, share), do: Enum.at(sorted, ceil(share * length(sorted)) - 1)

  defp seconds(ms), do: Float.round(ms / 1_000, 1)

  defp since(%{"since" => since}) do
    {:ok, at, _offset} = DateTime.from_iso8601(since)
    max(DateTime.diff(DateTime.utc_now(), at, :millisecond), 0)
  end

  defp metadata(environment_id, wake) do
    %{
      environment_id: environment_id,
      cause: Map.get(@atoms, wake["cause"]),
      waited: Map.get(@atoms, wake["waited"])
    }
  end

  defp cause(%{"visitor" => true}), do: "visitor"
  defp cause(%{"owed" => true}), do: "owed"
  defp cause(_args), do: "warm"

  defp waited(1), do: "none"
  defp waited(_later), do: "start_gate"
end
