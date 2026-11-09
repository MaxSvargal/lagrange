defmodule Mix.Tasks.Lagrange.Engine.Run.Trace do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Prints an engine run and its events in insertion order"

  @moduledoc """
  Prints the `engine_runs` row and every `engine_run_events` payload of one
  run, whole and in insertion order, or lists the latest runs
  (`engine/FR-598`):

      mix lagrange.engine.run.trace              # the most recent run
      mix lagrange.engine.run.trace --list       # the last 20 runs, one line each
      mix lagrange.engine.run.trace <run_id>     # that run

  Starts the repo of `Lagrange.Engine.Run` and nothing else, so no parked
  run resumes. An operator tool: payloads carry every tenant's material, it
  reads in raw SQL with no actor, and as a Mix task it is absent from a
  release.
  """
  use Mix.Task

  @run_fields ~w(id thread_id pipeline route state current_stage failed_stage terminal_cause
                 instruction started_at terminated_at inserted_at)
  @uuid_fields ~w(id thread_id)
  @headline_fields ~w(block phase subtype parent_tool_use_id role name tool_use_id
                      status streaming summary)

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.config")
    repo = start_repo()

    case args do
      ["--list"] -> list_runs(repo)
      [] -> trace(repo, latest_run_id(repo))
      [run_id] -> trace(repo, run_id)
      _ -> Mix.raise("usage: mix lagrange.engine.run.trace [--list | <run_id>]")
    end
  end

  @doc false
  @spec start_repo() :: module()
  def start_repo do
    repo = AshPostgres.DataLayer.Info.repo(Lagrange.Engine.Run, :read)
    {:ok, _} = Application.ensure_all_started(:ecto_sql, :temporary)
    {:ok, _started} = repo.__adapter__().ensure_all_started(repo.config(), :temporary)

    case repo.start_link(pool_size: 2) do
      {:ok, _pid} -> repo
      {:error, {:already_started, _pid}} -> repo
    end
  end

  defp list_runs(repo) do
    rows =
      query!(repo, """
      select id::text, coalesce(pipeline, '-'), state, inserted_at
      from engine_runs order by inserted_at desc limit 20
      """)

    if rows == [], do: Mix.shell().info("No runs.")

    now = Lagrange.Engine.Clock.now()

    Enum.each(rows, fn [id, pipeline, state, at] ->
      Mix.shell().info("#{id}  #{pad(pipeline, 32)} #{pad(state, 12)} #{age(at, now)}")
    end)
  end

  defp latest_run_id(repo) do
    case query!(repo, "select id::text from engine_runs order by inserted_at desc limit 1") do
      [[id]] -> id
      [] -> Mix.raise("No runs.")
    end
  end

  defp trace(repo, run_id) do
    select =
      Enum.map_join(@run_fields, ", ", &if(&1 in @uuid_fields, do: "#{&1}::text", else: &1))

    run =
      case query!(repo, "select #{select} from engine_runs where id = $1", [cast_uuid(run_id)]) do
        [row] -> row
        [] -> Mix.raise("No run #{run_id}.")
      end

    Mix.shell().info("=== run #{run_id} ===")

    @run_fields
    |> Enum.zip(run)
    |> Enum.each(fn {field, value} ->
      Mix.shell().info("  #{pad(field, 20)} #{present(value)}")
    end)

    events =
      query!(
        repo,
        "select seq, kind, payload, occurred_at from engine_run_events where run_id = $1 order by seq",
        [cast_uuid(run_id)]
      )

    Mix.shell().info("\n=== #{length(events)} events ===")

    # The payload is printed whole: a cut one can drop the key that says why the run ended.
    Enum.each(events, fn [seq, kind, payload, at] ->
      Mix.shell().info("\n[#{seq}] #{kind}#{headline(payload)}  #{at}")
      Mix.shell().info(indent(inspect(payload, pretty: true, limit: :infinity)))
    end)
  end

  defp headline(payload) when is_map(payload) do
    case Enum.filter(@headline_fields, &scalar?(Map.get(payload, &1))) do
      [] -> ""
      fields -> "  " <> Enum.map_join(fields, " ", &"#{&1}=#{brief(Map.get(payload, &1))}")
    end
  end

  defp headline(_payload), do: ""

  defp scalar?(value) when is_binary(value) or is_number(value) or is_boolean(value), do: true
  defp scalar?(_value), do: false

  defp brief(value) when is_binary(value), do: truncate(value, 60)
  defp brief(value), do: to_string(value)

  defp query!(repo, sql, params \\ []) do
    %{rows: rows} = Ecto.Adapters.SQL.query!(repo, sql, params)
    rows
  end

  defp cast_uuid(value) do
    case Ecto.UUID.dump(value) do
      {:ok, binary} -> binary
      :error -> Mix.raise("#{inspect(value)} is not a UUID.")
    end
  end

  defp age(%NaiveDateTime{} = at, now), do: age(DateTime.from_naive!(at, "Etc/UTC"), now)

  defp age(%DateTime{} = at, now) do
    seconds = DateTime.diff(now, at)

    cond do
      seconds < 60 -> "#{seconds}s"
      seconds < 3600 -> "#{div(seconds, 60)}m"
      seconds < 86_400 -> "#{div(seconds, 3600)}h"
      true -> "#{div(seconds, 86_400)}d"
    end
  end

  defp present(nil), do: "-"
  defp present(value) when is_binary(value), do: value
  defp present(value), do: to_string(value)

  defp pad(value, width), do: String.pad_trailing(to_string(value), width)

  defp truncate(value, max) do
    string = to_string(value)
    if String.length(string) > max, do: String.slice(string, 0, max) <> "...", else: string
  end

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))
end
