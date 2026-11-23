defmodule Mix.Tasks.Gatehouse.VmFlags do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints the ERL_AFLAGS a gate VM of this env's budget share starts with"
  @moduledoc """
  Prints the `ERL_AFLAGS` for a run's gate VM (`testing/FR-1478`): the env's
  own flags, then `+S N:N` for its share of the seat's CPUs and the busy-wait
  flags, by `Gatehouse.Budget.Schedulers.merge/2` over `GATEHOUSE_SEATS`,
  `GATEHOUSE_BUDGET_CORES`, `GATEHOUSE_RUN_WEIGHT` and `GATEHOUSE_HEAVY_RUNS`.
  A starter that is not Elixir reads the rule from here.

      mix gatehouse.vm_flags
  """

  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    Mix.Task.run("compile")
    cpus = Gatehouse.HeavyRun.Seat.cpus()
    Mix.shell().info(Gatehouse.Budget.Schedulers.merge(System.get_env(), cpus: cpus))
  end
end
