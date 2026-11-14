defmodule Lagrange.Loop.Steward.Audit do
  @moduledoc """
  The steward's audit trail, written by its runner and never by the model
  (`coding-loop/FR-365`, design D7): one decision-log row before an action
  and one after, in the columns of the orchestrator's `decisions.tsv`
  (date, session, repo, what, why, evidence, undo), and the same two as
  `steward` rows of the verdict stream. Every row carries `Acted-By:
  steward` (`coding-loop/FR-366`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Verdicts

  @default "/var/lib/lagrange/steward/decisions.tsv"
  @header ~w(date session repo what why evidence undo)
  @mark "Acted-By: steward"
  @cut 300

  @doc "The decision log: `opts[:log]`, `LAGRANGE_STEWARD_LOG`, else the host's default."
  @spec path(keyword()) :: Path.t()
  def path(opts), do: opts[:log] || Lagrange.Env.get("LAGRANGE_STEWARD_LOG") || @default

  @doc "The mark every row and commit of the steward carries."
  @spec mark() :: String.t()
  def mark, do: @mark

  @doc """
  Appends the row of `phase` (`start` or `result`) for `entry` acting on
  `trigger` to the decision log and the stream of `ctx`.
  """
  @spec row(map(), String.t(), map(), map(), map()) :: :ok
  def row(ctx, phase, entry, trigger, fields) do
    what = "#{phase} #{entry.action}: #{fields[:what]}"
    why = "trigger #{trigger["id"]}; policy entry #{entry.id}"
    evidence = "#{fields[:evidence]}; #{@mark}"

    append_log(ctx.log, [
      DateTime.to_iso8601(ctx.now),
      "steward",
      ctx.repo,
      what,
      why,
      evidence,
      fields[:undo] || undo(entry.action)
    ])

    Verdicts.append(ctx.stream, %{
      "row" => "steward",
      "id" => "steward:#{entry.id}:#{trigger["id"]}:#{fields[:attempt]}/#{phase}",
      "repo" => ctx.repo,
      "phase" => phase,
      "trigger" => trigger["id"],
      "entry" => entry.id,
      "action" => to_string(entry.action),
      "what" => cut(to_string(fields[:what])),
      "acted_by" => "steward",
      "at" => DateTime.to_iso8601(ctx.now)
    })

    :ok
  end

  @doc "The decision-log rows at `path` as maps of the header's columns, oldest first."
  @spec rows(Path.t()) :: [map()]
  def rows(path) do
    case File.read(path) do
      {:ok, text} ->
        [_header | lines] = String.split(text, "\n", trim: true)
        Enum.map(lines, &(@header |> Enum.zip(String.split(&1, "\t")) |> Map.new()))

      {:error, _} ->
        []
    end
  end

  defp append_log(path, columns) do
    File.mkdir_p!(Path.dirname(path))
    if not File.exists?(path), do: File.write!(path, Enum.join(@header, "\t") <> "\n")
    line = Enum.map_join(columns, "\t", &clean/1) <> "\n"
    File.write!(path, line, [:append])
  end

  defp clean(value), do: value |> to_string() |> String.replace(~r/[\t\r\n]+/, " ") |> cut()

  defp cut(text), do: String.slice(text, 0, @cut)

  defp undo(:land), do: "revert the merge on main and push main and green"
  defp undo(:deploy), do: "deploy the previous refs/deploy/staging or run mix host.rollback"
  defp undo(:approve), do: "revert the approval commit"
  defp undo(:converge), do: "converge the host from the previous inventory commit"
  defp undo(:answer), do: "answer the run again"
  defp undo(:rerun), do: "nothing to undo; a rerun writes only a row"
end
