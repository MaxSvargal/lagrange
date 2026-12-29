defmodule Mix.Tasks.Gatehouse.Person do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a person's runbook up to its first failure, now or from the queue"
  @moduledoc """
  Runs the steps of a runbook in order and stops at the first that fails
  (`coding-loop/FR-472`); the steps and their file are
  `Gatehouse.Person.Runbook`. The queue (`coding-loop/FR-686`) holds
  runbooks until the orchestrator approves them; `Gatehouse.Person.Queue`. `run` runs a change's
  person steps under the recorded standing grant, `Gatehouse.Person.Run`.

      mix gatehouse.person RUNBOOK [--dry-run]
      mix gatehouse.person run CHANGE [--file person/FILE] [--dry-run]
      mix gatehouse.person queue add RUNBOOK
      mix gatehouse.person queue approve NAME
      mix gatehouse.person queue status
      mix gatehouse.person queue run
      mix gatehouse.person queue install [--print]

  Each step prints `step N KIND exit E Ss`, also appended to `RUNBOOK.log`,
  or `skipped` when the tree already holds its result; the summary line
  comes last. `RUNBOOK --dry-run` runs every step but `push` on a throwaway
  clone and leaves the directory alone (`coding-loop/FR-2163`); a runbook of
  the queue is rehearsed by its path. `run CHANGE --dry-run` lists the steps
  and runs none. Exits 1 when it stopped, 2 when the runbook
  cannot run or a queue command is refused. `queue run` exits 0 also while
  another runner holds the queue (`coding-loop/FR-687`).
  """
  use Mix.Task

  alias Gatehouse.Person.{Queue, Runbook}

  @usage """
  usage: mix gatehouse.person RUNBOOK [--dry-run]
         mix gatehouse.person run CHANGE [--file person/FILE] [--dry-run]
         mix gatehouse.person queue add RUNBOOK | approve NAME | status | run | install [--print]\
  """

  @impl Mix.Task
  def run(["queue", "add", path]), do: done(Queue.add(path), "pending")
  def run(["queue", "approve", name]), do: done(Queue.approve(name), "approved")

  def run(["queue", "run"]) do
    Queue.run(fn line -> Mix.shell().info(line) end)
    :ok
  end

  def run(["queue", "install" | rest]) when rest in [[], ["--print"]] do
    case Queue.install(Gatehouse.Config.root(), print: rest == ["--print"]) do
      {:ok, lines} -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
      {:error, reason} -> refuse(reason)
    end
  end

  def run(["queue", "status"]) do
    case Queue.status() do
      [] -> Mix.shell().info("person queue: empty (#{Queue.root()})")
      items -> for {dir, name, state} <- items, do: Mix.shell().info("#{dir}/#{name}: #{state}")
    end
  end

  def run(["queue" | _]), do: refuse(@usage)

  def run(["run" | argv]) do
    case OptionParser.parse(argv, strict: [file: :string, dry_run: :boolean]) do
      {opts, [change], []} ->
        Gatehouse.Config.root()
        |> Gatehouse.Person.Run.run(change, fn line -> Mix.shell().info(line) end, opts)
        |> finished()

      _ ->
        refuse(@usage)
    end
  end

  def run(argv) do
    case OptionParser.parse(argv, strict: [dry_run: :boolean]) do
      {opts, [path], []} ->
        finished(Runbook.run(path, fn line -> Mix.shell().info(line) end, opts))

      _ ->
        refuse(@usage)
    end
  end

  defp finished({:ok, _}), do: :ok
  defp finished({:stopped, _, _, _, _}), do: exit({:shutdown, 1})
  defp finished({:error, reason}), do: refuse(reason)

  defp done({:ok, path}, state), do: Mix.shell().info("person queue: #{state} #{path}")
  defp done({:error, reason}, _state), do: refuse(reason)

  defp refuse(reason) do
    Mix.shell().error("gatehouse.person: #{reason}")
    exit({:shutdown, 2})
  end
end
