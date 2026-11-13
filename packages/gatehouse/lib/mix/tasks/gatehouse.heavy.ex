defmodule Mix.Tasks.Gatehouse.Heavy do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a command as a heavy run, or queues one"
  @moduledoc """
  Runs a command under `Gatehouse.HeavyRun.hold/2`, so a hand-run Molecule
  scenario or image build holds the lock exactly as long as it runs, and
  exits with the command's status. `enqueue` puts it in the machine's
  heavy-run queue instead (`Gatehouse.HeavyRun.Queue`, `testing/FR-1239`) and
  prints the run's id at once: runs start in the order they were enqueued as
  seats free, a run with `--after` only once that run ended.

      mix gatehouse.heavy -- molecule test -s push_deploy
      mix gatehouse.heavy enqueue [--after ID] -- mix prepush
  """
  use Mix.Task

  alias Gatehouse.HeavyRun.Queue

  @usage "usage: mix gatehouse.heavy -- COMMAND [ARGS] | enqueue [--after ID] -- COMMAND [ARGS]"

  @impl Mix.Task
  def run(["enqueue" | args]) do
    {flags, command} = split(args)
    {opts, _, _} = OptionParser.parse(flags, strict: [after: :string])

    case Queue.enqueue(command, after: opts[:after], root: Gatehouse.Config.root()) do
      {:ok, id} -> IO.puts(id)
      {:error, message} -> Mix.raise("mix gatehouse.heavy: #{message}")
    end
  end

  def run(["--" | command]), do: run(command)

  def run([executable | args] = command) do
    path =
      System.find_executable(executable) ||
        Mix.raise("mix gatehouse.heavy: no executable named #{executable}")

    status =
      Gatehouse.HeavyRun.hold(
        Enum.join(command, " "),
        fn ->
          {_output, status} =
            System.cmd(path, args, into: IO.stream(:stdio, :line), stderr_to_stdout: true)

          status
        end,
        root: Gatehouse.Config.root()
      )

    if status != 0, do: exit({:shutdown, status})
  end

  def run([]), do: Mix.raise(@usage)

  defp split(args) do
    case Enum.split_while(args, &(&1 != "--")) do
      {flags, ["--" | command]} -> {flags, command}
      {_flags, []} -> Mix.raise(@usage)
    end
  end
end
