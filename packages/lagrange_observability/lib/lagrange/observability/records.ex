defmodule Lagrange.Observability.Records do
  @moduledoc """
  The kept batches' records read back for the console
  (`monitoring-console/FR-003`, `FR-004`, `FR-005`, `FR-009`): the event
  records of given envelope kinds in a range, and each metric name's and
  event kind's record count and last time.
  """
  @moduledoc tier: :internal

  @type event :: %{
          at: DateTime.t(),
          kind: String.t(),
          source_id: String.t(),
          data: map(),
          repo: String.t() | nil,
          change: String.t() | nil,
          task: String.t() | nil,
          lane: String.t() | nil,
          account: String.t() | nil,
          envelope: map()
        }

  @doc """
  The event records whose envelope kind is in `kinds` and whose own time
  (the envelope `at`, else the batch's) is in `[from, to)`, oldest first.
  A record is never sent before it happens, so only batches sent from
  `from` on are read. With `envelope: false` the envelope keeps only its
  kind and data. With `steps: :per_run` a gate run's `gate_step` records
  (one lane, gate and time, so one tree) are read as one: its `compile`
  step, else its first step by name.
  """
  @spec events([String.t()], {DateTime.t(), DateTime.t()}, keyword()) :: [event()]
  def events(kinds, {from, to}, opts \\ []) do
    %{rows: rows} =
      query!(
        """
        WITH x AS (
          SELECT b.seq, b.source_id, r, COALESCE(r -> 'envelope', '{}') AS e
          FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
          WHERE b.seq >= $1 AND r ->> 'kind' = 'event'
            AND COALESCE(r -> 'envelope', '{}') ->> 'kind' = ANY($2)
        ), y AS (
          SELECT * FROM x WHERE NOT ($4 AND e ->> 'kind' = 'gate_step')
          UNION ALL
          (SELECT DISTINCT ON (e ->> 'lane', e -> 'data' ->> 'gate', e ->> 'at') *
           FROM x WHERE $4 AND e ->> 'kind' = 'gate_step'
           ORDER BY e ->> 'lane', e -> 'data' ->> 'gate', e ->> 'at',
             e -> 'data' ->> 'step' = 'compile' DESC, e -> 'data' ->> 'step')
        )
        SELECT seq, source_id, CASE WHEN $3 THEN e END, e -> 'at', e ->> 'kind',
          CASE WHEN $3 THEN NULL ELSE e -> 'data' END,
          COALESCE(r ->> 'repo', e ->> 'repo'), COALESCE(r ->> 'change', e ->> 'change'),
          COALESCE(r ->> 'task', e ->> 'task'), COALESCE(r ->> 'lane', e ->> 'lane'),
          COALESCE(r ->> 'account', e ->> 'account')
        FROM y
        """,
        [
          micros(from),
          kinds,
          Keyword.get(opts, :envelope, true),
          Keyword.get(opts, :steps) == :per_run
        ]
      )

    for [seq, source_id, envelope, at, kind, data, repo, change, task, lane, account] <- rows,
        at = at(at, seq),
        within?(at, from, to) do
      data = if envelope, do: envelope["data"], else: data

      %{
        at: at,
        kind: kind,
        source_id: Ecto.UUID.cast!(source_id),
        data: data || %{},
        repo: repo,
        change: change,
        task: task,
        lane: lane,
        account: account,
        envelope: envelope || %{"kind" => kind, "data" => data || %{}}
      }
    end
    |> Enum.sort_by(&DateTime.to_unix(&1.at, :microsecond))
  end

  @gate_steps """
  WITH x AS (
    SELECT b.seq, b.source_id, r, r -> 'envelope' AS e
    FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
    WHERE b.seq >= $1 AND r ->> 'kind' = 'event' AND r -> 'envelope' ->> 'kind' = 'gate_step'
  ), y AS (
    SELECT source_id, COALESCE(e -> 'data', '{}') AS d,
      CASE WHEN e ->> 'at' ~ '^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d+)?(Z|[+-]\\d{2}:?\\d{2})$'
        THEN (e ->> 'at')::timestamptz ELSE to_timestamp(seq / 1000000.0) END AS at,
      COALESCE(r ->> 'repo', e ->> 'repo') AS repo,
      COALESCE(r ->> 'change', e ->> 'change') AS change
    FROM x
  ), z AS (
    SELECT source_id, d, at, change, d ->> 'status' AS st,
      CASE WHEN jsonb_typeof(d -> 'seconds') = 'number' THEN (d ->> 'seconds')::float8 ELSE 0 END AS s
    FROM y
    WHERE at >= $2 AND at < $3 AND ($4::text IS NULL OR repo = $4)
      AND (repo IS NULL OR NOT repo = ANY($5::text[]))
  )
  """

  @doc """
  The `gate_step` records whose own time is in `[from, to)`, kept to
  `repo` when set, or to every repository but those of `{:except, repos}`, summed per source and step in the database: runs per
  outcome, wall seconds (a record without numeric `seconds` counts 0), the
  nearest-rank p50 and p95 of the passed and failed runs' seconds, the p50
  of `wait_s`, the sum of `cpu_s` and the max of `peak_mb` (`nil` where no
  record holds the figure); and the failed records, newest first.
  """
  @spec gate_steps({DateTime.t(), DateTime.t()}, String.t() | nil | {:except, [String.t()]}) ::
          %{steps: [map()], failed: [map()]}
  def gate_steps({from, to}, {:except, repos}),
    do: steps([micros(from), from, to, nil, repos])

  def gate_steps({from, to}, repo), do: steps([micros(from), from, to, repo, []])

  defp steps(params) do
    %{rows: steps} =
      query!(
        @gate_steps <>
          """
          SELECT source_id, d ->> 'step', count(*),
            count(*) FILTER (WHERE st IN ('ok', 'warned')),
            count(*) FILTER (WHERE st = 'failed'),
            count(*) FILTER (WHERE st = 'cached'),
            count(*) FILTER (WHERE st IN ('unaffected', 'skipped')),
            sum(s),
            percentile_disc(0.5) WITHIN GROUP (ORDER BY s) FILTER (WHERE st IN ('ok', 'warned', 'failed')),
            percentile_disc(0.95) WITHIN GROUP (ORDER BY s) FILTER (WHERE st IN ('ok', 'warned', 'failed')),
            percentile_disc(0.5) WITHIN GROUP (ORDER BY #{number("wait_s")}),
            sum(#{number("cpu_s")}),
            max(#{number("peak_mb")})
          FROM z GROUP BY 1, 2
          """,
        params
      )

    %{rows: failed} =
      query!(
        @gate_steps <>
          "SELECT source_id, at, d, change FROM z WHERE st = 'failed' ORDER BY at DESC",
        params
      )

    %{
      steps:
        for [source_id, step, runs, passed, failed, cached, unaffected, wall | figures] <- steps do
          [p50, p95, wait, cpu, peak_mb] = figures

          %{
            source_id: Ecto.UUID.cast!(source_id),
            step: step,
            runs: runs,
            passed: passed,
            failed: failed,
            cached: cached,
            unaffected: unaffected,
            wall: wall,
            p50: p50,
            p95: p95,
            wait: wait,
            cpu: cpu,
            peak_mb: peak_mb
          }
        end,
      failed:
        for [source_id, at, data, change] <- failed do
          %{source_id: Ecto.UUID.cast!(source_id), at: at, data: data, change: change}
        end
    }
  end

  defp number(key),
    do: "CASE WHEN jsonb_typeof(d -> '#{key}') = 'number' THEN (d ->> '#{key}')::float8 END"

  @doc """
  The count and last time of the records whose own time is in `[from, to)`,
  keyed `{:metric, name}` or `{:event, kind}`: a metric's `time`, an
  event's envelope `at`, else the batch's.
  """
  @spec counts({DateTime.t(), DateTime.t()}) :: %{
          {:metric | :event, String.t()} => %{count: pos_integer(), last: DateTime.t()}
        }
  def counts({from, to}) do
    %{rows: metrics} =
      query!(
        """
        SELECT r ->> 'name', count(*), max(t.at)
        FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r,
          LATERAL (SELECT CASE WHEN jsonb_typeof(r -> 'time') = 'number'
            THEN floor((r ->> 'time')::numeric / 1000)::bigint ELSE b.seq END AS at) t
        WHERE b.seq >= $1 AND r ->> 'kind' = 'metric' AND t.at >= $1 AND t.at < $2
        GROUP BY 1
        """,
        [micros(from), micros(to)]
      )

    %{rows: events} =
      query!(
        """
        SELECT r -> 'envelope' ->> 'kind', r -> 'envelope' ->> 'at', b.seq
        FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
        WHERE b.seq >= $1 AND r ->> 'kind' = 'event'
        """,
        [micros(from)]
      )

    metric_counts =
      for [name, count, last] <- metrics, is_binary(name), into: %{} do
        {{:metric, name}, %{count: count, last: DateTime.from_unix!(last, :microsecond)}}
      end

    events
    |> Enum.flat_map(fn [kind, text, seq] ->
      at = at(text, seq)
      if is_binary(kind) and within?(at, from, to), do: [{kind, at}], else: []
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {kind, ats} ->
      {{:event, kind}, %{count: length(ats), last: Enum.max(ats, DateTime)}}
    end)
    |> Map.merge(metric_counts)
  end

  @doc """
  What each source's records since `from` say about it, keyed by source id:
  `host`, the latest `host.name` of its metrics (`nil` when none), and
  `repos`, the repositories its events and states name.
  """
  @spec sources(DateTime.t()) :: %{String.t() => %{host: String.t() | nil, repos: [String.t()]}}
  def sources(from) do
    %{rows: rows} =
      query!(
        """
        SELECT b.source_id,
          (array_agg(r -> 'attributes' ->> 'host.name' ORDER BY b.seq DESC)
            FILTER (WHERE r ->> 'kind' = 'metric' AND r -> 'attributes' ? 'host.name'))[1],
          array_agg(DISTINCT r ->> 'repo') FILTER (WHERE r ->> 'kind' IN ('event', 'state'))
        FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
        WHERE b.seq >= $1 AND r ->> 'kind' IN ('metric', 'event', 'state')
        GROUP BY 1
        """,
        [micros(from)]
      )

    for [source_id, host, repos] <- rows, into: %{} do
      {Ecto.UUID.cast!(source_id),
       %{host: host, repos: (repos || []) |> Enum.reject(&(&1 in [nil, ""])) |> Enum.sort()}}
    end
  end

  defp within?(at, from, to),
    do: DateTime.compare(at, from) != :lt and DateTime.compare(at, to) == :lt

  defp at(text, seq) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _offset} -> at
      _error -> DateTime.from_unix!(seq, :microsecond)
    end
  end

  defp at(_text, seq), do: DateTime.from_unix!(seq, :microsecond)

  defp micros(at), do: DateTime.to_unix(at, :microsecond)

  defp query!(sql, params), do: Lagrange.Resource.repo().query!(sql, params)
end
