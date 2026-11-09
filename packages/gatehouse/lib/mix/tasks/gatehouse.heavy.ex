defmodule Mix.Tasks.Gatehouse.Heavy do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a command as the machine's one heavy run"
  @moduledoc """
  Runs a command under `Gatehouse.HeavyRun.hold/2`, so a hand-run Molecule
  scenario or image build holds the lock exactly as long as it runs, and
  exits with the command's status.

      mix gatehouse.heavy -- molecule test -s push_deploy
      mix gatehouse.heavy -- docker build -t image .
  """
  use Mix.Task

  @impl Mix.Task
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

  def run([]), do: Mix.raise("usage: mix gatehouse.heavy -- COMMAND [ARGS]")
end
