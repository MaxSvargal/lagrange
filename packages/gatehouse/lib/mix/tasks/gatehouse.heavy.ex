defmodule Mix.Tasks.Gatehouse.Heavy do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Queues a heavy run, waits on one or lists the queue"
  @moduledoc """
  The door to the machine's heavy-run queue (`Gatehouse.HeavyRun.Queue`,
  `testing/FR-1239` to `testing/FR-1241`, `deployment/FR-386`).

      mix gatehouse.heavy enqueue [--after ID] [--timeout MIN] [--supersede] [--branch B --sha S [--repo DIR]] -- mix prepush
      mix gatehouse.heavy wait ID [--deadline MIN]
      mix gatehouse.heavy cancel ID [--note TEXT]
      mix gatehouse.heavy status | boot
      mix gatehouse.heavy -- molecule test -s push_deploy

  `enqueue` prints the run's id; runs start in enqueue order as seats free, one
  with `--after` once that run ended, its `--timeout` counted from the start.
  With `--branch` and `--sha` a run supersedes each queued run of that branch
  but `main` whose sha is an ancestor of `S` in the repository `DIR`. `wait`
  exits with the run's status after its log's last 40 lines: 75 for a lost
  run, 130 for a superseded one, 124 at the deadline. `cancel` ends a queued
  run, or stops a running one with every process under it and frees its seat,
  with exit 130 and the note in its log, and refuses, exit 2, an ended or
  lost run (`deployment/FR-393`, `testing/FR-1324`). `boot` is a host's start
  pass. `--supersede` first cancels each queued or running run of the same command in the same
  worktree or on the same branch but `main` (`testing/FR-1325`). A bare command is `enqueue` then `wait`; inside a heavy run it runs.
  """
  use Mix.Task

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.Queue

  @usage "usage: mix gatehouse.heavy enqueue [--after ID] [--timeout MIN] " <>
           "[--supersede] [--branch B --sha S [--repo DIR]] -- COMMAND [ARGS] | " <>
           "wait ID [--deadline MIN] | cancel ID [--note TEXT] | status | boot | -- COMMAND [ARGS]"

  @impl Mix.Task
  def run(["enqueue" | args]) do
    {flags, command} = split(args)

    {opts, _, _} =
      OptionParser.parse(flags,
        strict: [
          after: :string,
          timeout: :float,
          branch: :string,
          sha: :string,
          repo: :string,
          supersede: :boolean
        ]
      )

    ticket = [after: opts[:after], timeout_ms: ms(opts[:timeout]), root: root()]
    ticket = ticket ++ Keyword.take(opts, [:branch, :sha, :repo, :supersede])

    case Queue.enqueue(command, ticket) do
      {:ok, id} -> IO.puts(id)
      {:error, message} -> Mix.raise("mix gatehouse.heavy: #{message}")
    end
  end

  def run(["wait", id | args]) do
    {opts, _, _} = OptionParser.parse(args, strict: [deadline: :float])
    finish(Queue.wait(id, deadline_ms: ms(opts[:deadline])))
  end

  def run(["cancel", id | args]) do
    {opts, _, _} = OptionParser.parse(args, strict: [note: :string])

    case Queue.cancel(id, note: opts[:note]) do
      :ok ->
        IO.puts("cancelled #{id}")

      {:error, message} ->
        IO.puts(:stderr, "mix gatehouse.heavy: #{message}")
        exit({:shutdown, 2})
    end
  end

  def run(["status"]) do
    IO.puts(Queue.status())
    IO.puts(Gatehouse.Budget.Schedulers.census_line())
  end

  def run(["boot"]), do: Queue.boot()
  def run(["--" | command]), do: run_command(command)
  def run([]), do: Mix.raise(@usage)
  def run(command), do: run_command(command)

  defp run_command([]), do: Mix.raise(@usage)

  defp run_command([executable | args] = command) do
    if HeavyRun.inside?() do
      path =
        System.find_executable(executable) ||
          Mix.raise("mix gatehouse.heavy: no executable named #{executable}")

      {_output, status} =
        System.cmd(path, args, into: IO.stream(:stdio, :line), stderr_to_stdout: true)

      if status != 0, do: exit({:shutdown, status})
    else
      case Queue.enqueue(command, root: root()) do
        {:ok, id} ->
          IO.puts(:stderr, "heavy run #{id}: queued")
          finish(Queue.wait(id, follow: true))

        {:error, message} ->
          Mix.raise("mix gatehouse.heavy: #{message}")
      end
    end
  end

  defp finish({:ok, 0}), do: :ok
  defp finish({:ok, status}), do: exit({:shutdown, status})
  defp finish({:error, message}), do: Mix.raise("mix gatehouse.heavy: #{message}")

  defp split(args) do
    case Enum.split_while(args, &(&1 != "--")) do
      {flags, ["--" | command]} -> {flags, command}
      {_flags, []} -> Mix.raise(@usage)
    end
  end

  defp ms(nil), do: nil
  defp ms(minutes), do: round(minutes * 60_000)

  defp root, do: Gatehouse.Config.root()
end
