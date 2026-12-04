defmodule Lagrange.Observability.Records do
  @moduledoc """
  The kept records read back for the console
  (`monitoring-console/FR-003`, `FR-004`, `FR-005`, `FR-009`, `observability/FR-026`):
  the event rows of given kinds in a range, and each metric name's and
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
          estimated: boolean(),
          envelope: map()
        }

  @doc """
  The event rows whose kind is in `kinds` and whose time is in
  `[from, to)`, oldest first (`observability/FR-026`). `repo:` keeps one
  repository, or every one but those of `{:except, repos}`. With
  `envelope: false` the envelope keeps only its kind and data. With
  `steps: :per_run` a gate run's `gate_step` rows (one lane, gate and
  time, so one tree) are read as one: its `compile` step, else its first
  step by name.
  """
  @spec events([String.t()], {DateTime.t(), DateTime.t()}, keyword()) :: [event()]
  def events(kinds, {from, to}, opts \\ []) do
    {repo, except} = scope(Keyword.get(opts, :repo))

    %{rows: rows} =
      query!(
        """
        WITH x AS (
          SELECT * FROM observability_events
          WHERE kind = ANY($1) AND at >= $2 AND at < $3
            AND ($4::text IS NULL OR repo = $4)
            AND (repo IS NULL OR NOT repo = ANY($5::text[]))
        ), y AS (
          SELECT * FROM x WHERE NOT ($6 AND kind = 'gate_step')
          UNION ALL
          (SELECT DISTINCT ON (lane, data ->> 'gate', at) * FROM x
           WHERE $6 AND kind = 'gate_step'
           ORDER BY lane, data ->> 'gate', at,
             data ->> 'step' = 'compile' DESC, data ->> 'step')
        )
        SELECT source_id, event_id, kind, at, estimated, repo, change, task, lane, account, data,
          CASE WHEN $7 THEN envelope END
        FROM y ORDER BY at, seq, event_id
        """,
        [
          kinds,
          naive(from),
          naive(to),
          repo,
          except,
          Keyword.get(opts, :steps) == :per_run,
          Keyword.get(opts, :envelope, true)
        ]
      )

    envelope? = Keyword.get(opts, :envelope, true)

    for [source_id, id, kind, at, estimated, repo, change, task, lane, account, data, sent] <-
          rows do
      at = DateTime.from_naive!(at, "Etc/UTC")
      data = data || %{}

      dimensions = %{
        "repo" => repo,
        "change" => change,
        "task" => task,
        "lane" => lane,
        "account" => account
      }

      %{
        at: at,
        kind: kind,
        source_id: Ecto.UUID.cast!(source_id),
        data: data,
        repo: repo,
        change: change,
        task: task,
        lane: lane,
        account: account,
        estimated: estimated,
        envelope:
          if envelope? do
            dimensions
            |> Map.merge(%{"id" => id, "kind" => kind, "at" => DateTime.to_iso8601(at)})
            |> Map.reject(fn {_key, value} -> is_nil(value) end)
            |> Map.merge(sent || %{})
            |> Map.put("data", data)
          else
            %{"kind" => kind, "data" => data}
          end
      }
    end
  end

  defp scope(nil), do: {nil, []}
  defp scope({:except, repos}), do: {nil, repos}
  defp scope(repo) when is_binary(repo), do: {repo, []}

  defp naive(at), do: at |> DateTime.shift_zone!("Etc/UTC") |> DateTime.to_naive()

  @gate_steps """
  WITH x AS (
    SELECT source_id, at, change, kind, COALESCE(data, '{}'::jsonb) AS data
    FROM observability_events
    WHERE kind IN ('gate_step', 'gate_steps') AND at >= $1 AND at < $2
      AND ($3::text IS NULL OR repo = $3)
      AND (repo IS NULL OR NOT repo = ANY($4::text[]))
  ), y AS (
    SELECT source_id, at, change, data AS d,
      CASE WHEN jsonb_typeof(data -> 'seconds') = 'number' THEN (data ->> 'seconds')::float8 ELSE 0 END AS s
    FROM x WHERE kind = 'gate_step'
    UNION ALL
    SELECT x.source_id, x.at, x.change,
      CASE WHEN i = 1 THEN e - 'seconds' - 'count'
        ELSE jsonb_build_object('step', e -> 'step', 'status', e -> 'status') END,
      CASE WHEN jsonb_typeof(e -> 'seconds') = 'number' THEN (e ->> 'seconds')::float8 / k.c ELSE 0 END
    FROM x,
      jsonb_array_elements(CASE WHEN jsonb_typeof(x.data -> 'steps') = 'array'
        THEN x.data -> 'steps' ELSE '[]'::jsonb END) e,
      LATERAL (SELECT CASE WHEN jsonb_typeof(e -> 'count') = 'number'
        THEN greatest((e ->> 'count')::numeric::int, 1) ELSE 1 END AS c) k,
      generate_series(1, k.c) i
    WHERE x.kind = 'gate_steps'
  ), z AS (
    SELECT source_id, d, at, change, d ->> 'status' AS st, s FROM y
  )
  """

  @doc """
  The `gate_step` event rows whose time is in `[from, to)`, with each
  `gate_steps` summary entry read as its `count` steps of `seconds / count`
  each, its other figures on the first (`monitoring-console/FR-012`), kept to
  `repo` when set, or to every repository but those of `{:except, repos}`, summed per source and step in the database: runs per
  outcome, wall seconds (a record without numeric `seconds` counts 0), the
  nearest-rank p50 and p95 of the passed and failed runs' seconds, the p50
  of `wait_s`, the sum of `cpu_s` and the max of `peak_mb` (`nil` where no
  record holds the figure); and the failed records, newest first.
  """
  @spec gate_steps({DateTime.t(), DateTime.t()}, String.t() | nil | {:except, [String.t()]}) ::
          %{steps: [map()], failed: [map()]}
  def gate_steps({from, to}, {:except, repos}),
    do: steps([naive(from), naive(to), nil, repos])

  def gate_steps({from, to}, repo), do: steps([naive(from), naive(to), repo, []])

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
          %{
            source_id: Ecto.UUID.cast!(source_id),
            at: DateTime.from_naive!(at, "Etc/UTC"),
            data: data,
            change: change
          }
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
        "SELECT kind, count(*), max(at) FROM observability_events WHERE at >= $1 AND at < $2 GROUP BY 1",
        [naive(from), naive(to)]
      )

    metric_counts =
      for [name, count, last] <- metrics, is_binary(name), into: %{} do
        {{:metric, name}, %{count: count, last: DateTime.from_unix!(last, :microsecond)}}
      end

    for [kind, count, last] <- events, into: metric_counts do
      {{:event, kind}, %{count: count, last: DateTime.from_naive!(last, "Etc/UTC")}}
    end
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

  defp micros(at), do: DateTime.to_unix(at, :microsecond)

  defp query!(sql, params), do: Lagrange.Resource.repo().query!(sql, params)
end
