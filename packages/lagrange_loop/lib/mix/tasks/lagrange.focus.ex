defmodule Mix.Tasks.Lagrange.Focus do
  use Boundary, classify_to: Lagrange.Loop
  @shortdoc "Runs named test files on the check host the precommit route picks, else here"
  @moduledoc """
  A coder's focused test run (`coding-loop/FR-1660`, `Lagrange.Loop.FocusedTests`).

      mix lagrange.focus PATH[:LINE] [PATH[:LINE] ...]

  Each PATH is a `*_test.exs` file under a `test/` directory, relative to the
  checkout's root. The run goes to the check host's `files:` entry when the
  precommit route picks a remote seat, and runs here as `mix test` when it
  picks this host or the seat refuses or loses the run. Exits with the run's
  status, 2 for a path the entry would refuse.
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    case Lagrange.Loop.FocusedTests.run(File.cwd!(), args) do
      0 -> :ok
      status -> exit({:shutdown, status})
    end
  end
end
