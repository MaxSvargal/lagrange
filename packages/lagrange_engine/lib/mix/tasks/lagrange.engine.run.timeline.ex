defmodule Mix.Tasks.Lagrange.Engine.Run.Timeline do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Prints a waterfall of one engine run"

  @moduledoc """
  A waterfall of one run, or of the latest with no id, in milliseconds from
  the run's insertion (`engine/FR-599`): a row per stage attempt, gate and
  Oban job of the run, and a row per span each
  `Lagrange.Engine.Timeline.Source` in `config :lagrange_engine,
  Lagrange.Engine.Timeline, sources: [...]` returns.

      mix lagrange.engine.run.timeline [<run_id>]

  Starts the repo of `Lagrange.Engine.Run` and nothing else, as
  `mix lagrange.engine.run.trace` does. An operator tool that reads every
  tenant's runs in raw SQL; as a Mix task it is absent from a release.
  """
  use Mix.Task

  alias Mix.Tasks.Lagrange.Engine.Run.Trace

  @engine_spans [
    uuid: """
    SELECT 'stage', role::text || ' attempt ' || attempt || coalesce(' ' || outcome::text, ''),
           coalesce(started_at, inserted_at), finished_at
      FROM engine_stages WHERE run_id = $1
    """,
    uuid: """
    SELECT 'gate', kind::text || ' ' || state::text, inserted_at, decided_at
      FROM engine_gates WHERE run_id = $1
    """,
    text: """
    SELECT 'job', regexp_replace(worker, '^.*\\.', '') || ' ' || state,
           coalesce(attempted_at, scheduled_at, inserted_at),
           coalesce(completed_at, discarded_at, cancelled_at)
      FROM oban_jobs WHERE args->>'run_id' = $1
    """
  ]

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.config")
    repo = Trace.start_repo()

    run_id =
      case args do
        [id] -> id
        [] -> latest(repo)
        _ -> Mix.raise("usage: mix lagrange.engine.run.timeline [<run_id>]")
      end

    uuid =
      case Ecto.UUID.dump(run_id) do
        {:ok, uuid} -> uuid
        :error -> Mix.raise("#{inspect(run_id)} is not a UUID.")
      end

    [inserted_at, state] =
      case Ecto.Adapters.SQL.query!(
             repo,
             "SELECT inserted_at, state FROM engine_runs WHERE id = $1",
             [uuid]
           ) do
        %{rows: [row]} -> row
        %{rows: []} -> Mix.raise("No run #{run_id}.")
      end

    start = naive(inserted_at)

    rows =
      Enum.sort_by(
        engine_spans(repo, uuid, run_id) ++ source_spans(run_id),
        & &1.at,
        NaiveDateTime
      )

    Mix.shell().info("run #{run_id} #{state} inserted #{inserted_at}")

    Enum.each(rows, fn row ->
      Mix.shell().info(
        String.pad_leading("+#{NaiveDateTime.diff(row.at, start, :millisecond)}ms", 12) <>
          String.pad_leading(duration(row), 12) <>
          "  " <> String.pad_trailing(row.lane, 10) <> row.name
      )
    end)

    Mix.shell().info("#{length(rows)} rows")
  end

  defp latest(repo) do
    case Ecto.Adapters.SQL.query!(
           repo,
           "SELECT id::text FROM engine_runs ORDER BY inserted_at DESC LIMIT 1",
           []
         ) do
      %{rows: [[id]]} -> id
      %{rows: []} -> Mix.raise("No runs.")
    end
  end

  defp engine_spans(repo, uuid, run_id) do
    for {key, sql} <- @engine_spans,
        [lane, name, at, ended] <-
          Ecto.Adapters.SQL.query!(repo, sql, [if(key == :uuid, do: uuid, else: run_id)]).rows,
        do: row(lane, name, at, ended)
  end

  defp source_spans(run_id) do
    for source <- sources(),
        span <- source.spans(run_id),
        do: row(span.lane, span.name, span.started_at, span.ended_at)
  end

  defp sources,
    do: Lagrange.Config.get_env(:lagrange_engine, Lagrange.Engine.Timeline, [])[:sources] || []

  defp row(lane, name, at, ended),
    do: %{lane: lane, name: name, at: naive(at), ended: ended && naive(ended)}

  defp duration(%{ended: nil}), do: "open"
  defp duration(row), do: "#{NaiveDateTime.diff(row.ended, row.at, :millisecond)}ms"

  defp naive(%DateTime{} = at), do: at |> DateTime.shift_zone!("Etc/UTC") |> DateTime.to_naive()
  defp naive(%NaiveDateTime{} = at), do: at
end
