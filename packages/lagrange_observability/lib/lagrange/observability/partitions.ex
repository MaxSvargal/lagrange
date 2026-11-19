defmodule Lagrange.Observability.Partitions do
  @moduledoc """
  The day partitions of `observability_batches` (`observability/FR-017`):
  one per UTC day of a batch's `seq`, created ahead, rows parked in the
  default partition moved into their day, and a day past the raw retention
  dropped whole.
  """
  @moduledoc tier: :internal

  @table "observability_batches"
  @default "observability_batches_default"
  @day_us 86_400_000_000
  @ahead 2

  @doc "The first `seq` of the oldest day still kept raw at `now`."
  @spec kept_from(DateTime.t()) :: integer()
  def kept_from(now) do
    now
    |> DateTime.to_date()
    |> Date.add(1 - Lagrange.Observability.Config.raw_retention_days())
    |> lower()
  end

  @doc "Whether a batch of `seq` is kept raw at `now`."
  @spec kept?(integer(), DateTime.t()) :: boolean()
  def kept?(seq, now), do: seq >= kept_from(now)

  @doc """
  Creates the partitions of today and the next two days and of every kept
  day parked in the default partition, then drops each day before the
  retention. Emits `[:lagrange, :observe, :partitions]` with the count of day
  partitions and of rows parked in the default one. Answers the days created
  and dropped.
  """
  @spec run(DateTime.t()) :: %{created: [Date.t()], dropped: [Date.t()]}
  def run(now \\ DateTime.utc_now()) do
    from = kept_from(now)
    today = DateTime.to_date(now)
    ahead = Enum.map(0..@ahead, &Date.add(today, &1))
    created = Enum.filter(Enum.uniq(ahead ++ parked_days(from)), &ensure/1)
    dropped = Enum.filter(days(), &(lower(&1) < from))
    Enum.each(dropped, &query!("DROP TABLE IF EXISTS #{name(&1)}"))
    expire_parked(from, now)

    :telemetry.execute(
      [:lagrange, :observe, :partitions],
      %{count: length(days()), parked: parked()},
      %{}
    )

    %{created: created, dropped: dropped}
  end

  @doc "Creates the partition of `date`, moving its parked rows; `true` when it was missing."
  @spec ensure(Date.t()) :: boolean()
  def ensure(date) do
    if exists?(date) do
      false
    else
      {lo, hi} = {lower(date), lower(Date.add(date, 1))}

      {:ok, _} =
        Lagrange.Resource.repo().transaction(fn ->
          query!("CREATE TABLE #{name(date)} (LIKE #{@table} INCLUDING DEFAULTS)")

          if parked?(lo, hi) do
            query!(
              "WITH moved AS (DELETE FROM #{@default} WHERE seq >= $1 AND seq < $2 RETURNING *) INSERT INTO #{name(date)} SELECT * FROM moved",
              [lo, hi]
            )
          end

          query!(
            "ALTER TABLE #{@table} ATTACH PARTITION #{name(date)} FOR VALUES FROM (#{lo}) TO (#{hi})"
          )
        end)

      true
    end
  end

  @doc "Every day that has its own partition, oldest first."
  @spec days() :: [Date.t()]
  def days do
    %{rows: rows} =
      query!(
        "SELECT c.relname FROM pg_inherits i JOIN pg_class c ON c.oid = i.inhrelid WHERE i.inhparent = $1::text::regclass",
        [@table]
      )

    rows
    |> Enum.flat_map(fn [name] -> day(name) end)
    |> Enum.sort(Date)
  end

  @doc "Rows parked in the default partition."
  @spec parked() :: non_neg_integer()
  def parked do
    %{rows: [[count]]} = query!("SELECT count(*) FROM #{@default}")
    count
  end

  defp parked_days(from) do
    %{rows: rows} =
      query!("SELECT DISTINCT seq / #{@day_us} FROM #{@default} WHERE seq >= $1", [from])

    Enum.map(rows, fn [day] -> Date.add(~D[1970-01-01], day) end)
  end

  defp expire_parked(from, now) do
    marked_before = DateTime.add(now, -Lagrange.Observability.Config.raw_retention_days(), :day)

    if parked?(0, from) do
      query!(
        "DELETE FROM #{@default} WHERE seq < $1 AND (folded_at IS NULL OR folded_at < $2)",
        [from, DateTime.to_naive(marked_before)]
      )
    end
  end

  defp parked?(lo, hi) do
    %{rows: [[found]]} =
      query!("SELECT EXISTS (SELECT 1 FROM #{@default} WHERE seq >= $1 AND seq < $2)", [lo, hi])

    found
  end

  defp exists?(date) do
    %{rows: [[found]]} = query!("SELECT to_regclass($1) IS NOT NULL", [name(date)])
    found
  end

  defp day(<<"observability_batches_p", y::binary-4, m::binary-2, d::binary-2>>) do
    case Date.from_iso8601("#{y}-#{m}-#{d}") do
      {:ok, date} -> [date]
      _ -> []
    end
  end

  defp day(_other), do: []

  defp name(date), do: "observability_batches_p" <> Date.to_iso8601(date, :basic)

  defp lower(date), do: Date.diff(date, ~D[1970-01-01]) * @day_us

  defp query!(sql, params \\ []), do: Lagrange.Resource.repo().query!(sql, params)
end
