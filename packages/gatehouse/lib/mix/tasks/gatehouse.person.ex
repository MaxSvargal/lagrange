defmodule Mix.Tasks.Gatehouse.Person do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a person's runbook up to its first failure"
  @moduledoc """
  Runs the steps of a runbook in order and stops at the first that fails
  (`coding-loop/FR-472`); the steps and their file are
  `Gatehouse.Person.Runbook`.

      mix gatehouse.person RUNBOOK

  Each step prints `step N KIND exit E Ss`, also appended to `RUNBOOK.log`;
  the summary line comes last. Exits 1 when it stopped, 2 when the runbook
  cannot run.
  """
  use Mix.Task

  alias Gatehouse.Person.Runbook

  @impl Mix.Task
  def run([path]) do
    case Runbook.run(path, fn line -> Mix.shell().info(line) end) do
      {:ok, _} -> :ok
      {:stopped, _, _, _, _} -> exit({:shutdown, 1})
      {:error, reason} -> refuse(reason)
    end
  end

  def run(_args), do: refuse("usage: mix gatehouse.person RUNBOOK")

  defp refuse(reason) do
    Mix.shell().error("gatehouse.person: #{reason}")
    exit({:shutdown, 2})
  end
end
