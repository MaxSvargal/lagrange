defmodule Mix.Tasks.Lagrange.Ship do
  @shortdoc "Lands each branch that merges and compiles on main, then queues the full suite"
  @moduledoc """
  Ships BRANCH... through `Ops.Ship` (`coding-loop/FR-256`): each branch,
  in order, merged alone onto the current `origin/main` with the merge
  drivers, its generated files rewritten and compiled, the migration chain it changes
  built on a scratch database (`coding-loop/FR-10242`), is pushed to `main`
  at once; no heavy check runs before a landing. A branch still conflicted
  is listed for one agent and one that does not compile is named; the
  others go on. The whole prepush of the
  last landed head is queued, not waited on. With `--log`, each landing
  appends one decisions row with its undo command. It exits non-zero when a
  branch did not land.

      mix lagrange.ship BRANCH... [--log PATH]
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, branches} = OptionParser.parse!(argv, strict: [log: :string])

    if branches == [], do: Mix.raise("usage: mix lagrange.ship BRANCH... [--log PATH]")

    case Ops.Ship.run(root(), branches, opts) do
      {:ok, %{conflicted: [], red: [], lost: []} = report} ->
        Mix.shell().info(Ops.Ship.format(report))

      {:ok, report} ->
        Mix.raise("lagrange.ship:\n" <> Ops.Ship.format(report))

      {:error, message} ->
        Mix.raise("lagrange.ship: " <> message)
    end
  end

  # `Ops.Gates.root/0` is the path of the tree that was compiled, which lies on a check host when the build came
  # from a seat (`coding-loop/FR-12438`); the landing is of the checkout the command stands in.
  defp root do
    {top, 0} = System.cmd("git", ["rev-parse", "--show-toplevel"])
    String.trim(top)
  end
end
