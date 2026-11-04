defmodule Mix.Tasks.Gatehouse.Debt.Init do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes an owner and an end date on each debt row"
  @moduledoc """
  Writes `# owner: <handle> until: <date>` on each row of a `debt: true`
  file of the `bookkeeping: [ratchets:]` table that lacks them
  (`testing/FR-929`): the row's change or its commit's author, and that
  commit's day plus 90 days, no sooner than 30 days from today.

      mix gatehouse.debt.init
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    case Gatehouse.Bookkeeping.DebtInit.write(Gatehouse.Config.root()) do
      [] -> Mix.shell().info("debt.init: every debt row names an owner and an end date")
      paths -> for path <- paths, do: Mix.shell().info("debt.init: wrote #{path}")
    end
  end
end
