defmodule Mix.Tasks.Gatehouse.Openspec.Rate do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints each stream's delivery rate over the landed tasks of the base"
  @moduledoc """
  The delivery rate of `verification/FR-1419`: per stream the tasks that
  landed on the base in the last `--days` days (28 by default), their weekly
  median and 20th percentile, the median changes landing on one day, the
  open tasks of approved and in-progress changes and the share a loop turn
  names.

      mix gatehouse.openspec.rate [--days N] [--json]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Metrics.History
  alias Gatehouse.OpenSpec.Rate

  @impl Mix.Task
  def run(args) do
    {opts, _rest, invalid} = OptionParser.parse(args, strict: [days: :integer, json: :boolean])
    if invalid != [], do: Mix.raise("rate: unknown option #{elem(hd(invalid), 0)}")
    root = Gatehouse.Config.root()
    base = Gatehouse.Base.ref(root)
    days = opts[:days] || 28

    history =
      case History.read(root, base) do
        {:ok, history} -> history
        {:error, line} -> Mix.raise("rate: #{line}")
      end

    figures =
      Rate.figures(
        %{
          history: history,
          events: Gatehouse.Events.decode(root),
          changes: Rate.changes(root),
          trailers: Rate.trailers(root, base)
        },
        days: days
      )

    if opts[:json], do: Mix.shell().info(JSON.encode!(json(figures))), else: print(figures)
  end

  defp json(figures) do
    %{
      "days" => figures.days,
      "tasks" => figures.tasks,
      "untrailered" => figures.untrailered,
      "streams" =>
        Map.new(figures.streams, fn {stream, f} ->
          {stream, f |> Map.new(fn {k, v} -> {Atom.to_string(k), v} end)}
        end)
    }
  end

  defp print(figures) do
    Mix.shell().info(
      "Delivery rate, last #{figures.days} days: #{figures.tasks} tasks, " <>
        "#{figures.untrailered} commits tick a task with no trailer"
    )

    for {stream, f} <- Enum.sort(figures.streams) do
      Mix.shell().info(
        "#{stream}#{if f.thin, do: " (thin)", else: ""}: #{f.tasks} landed, weekly " <>
          "#{Enum.join(f.weekly, "/")}, median #{f.median}, p20 #{f.p20}, " <>
          "changes per day #{f.same_day}, open #{f.open}, loop turns #{f.loop_turns}"
      )
    end
  end
end
