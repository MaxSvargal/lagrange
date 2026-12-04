defmodule Lagrange.Loop.Log do
  @moduledoc """
  What `mix lagrange.loop log` prints (`coding-loop/FR-006`): a loop's
  task runs with their verdicts, then every step and verdict in order.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @doc "The log of the loop of `root` whose id starts with `prefix`, or the newest one."
  @spec text(Path.t(), String.t() | nil) :: {:ok, String.t()} | {:error, String.t()}
  def text(root, prefix \\ nil) do
    root = Path.expand(root)

    loops =
      Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix}) |> Ash.read!()

    case List.first(loops) do
      nil ->
        {:error, "no loop of #{root}#{if prefix, do: " starts with #{prefix}"}"}

      loop ->
        runs = TaskRun |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!()
        events = Event |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!()

        {:ok,
         Enum.join(
           ["loop #{loop.id} #{Enum.join(loop.changes, ", ")}: #{loop.outcome || "running"}"] ++
             Enum.map(runs, fn run ->
               "run #{run.id} #{run.change} #{run.task}: #{run.state}#{if run.ask, do: " - " <> run.ask}"
             end) ++
             Enum.map(events, &line/1),
           "\n"
         ) <> "\n"}
    end
  end

  @doc "One event as a log line."
  @spec line(map()) :: String.t()
  def line(event) do
    data =
      event.data
      |> Map.drop(["note", "findings"])
      |> Enum.sort()
      |> Enum.map_join(" ", fn {k, v} -> "#{k}=#{value(v)}" end)

    findings = Map.get(event.data, "findings", [])
    note = if event.data["note"], do: " note=" <> JSON.encode!(event.data["note"]), else: ""
    found = if findings == [], do: "", else: " findings=#{length(findings)}"
    "#{event.seq} #{event.kind} #{event.change} #{data}#{found}#{note}"
  end

  defp value(v) when is_binary(v), do: v
  defp value(v), do: JSON.encode!(v)
end
