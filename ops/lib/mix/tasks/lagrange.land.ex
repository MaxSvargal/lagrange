defmodule Mix.Tasks.Lagrange.Land do
  @shortdoc "Merges branches onto origin/main in a land/ worktree, gates it, prints the push"
  @moduledoc """
  Lands BRANCH... up to the push through `Ops.Land` (`coding-loop/FR-249`):
  a `land/NAME` worktree from `origin/main` beside the main checkout, each
  branch merged with `git merge --no-edit` as the orchestrator,
  `origin/main` merged in, one `mix prepush`, and one more merge and
  prepush round when `origin/main` moved (`coding-loop/FR-251`). It prints
  the atomic push to `main` and `green` and never pushes.
  NAME defaults to the first branch's last segment; running it again reuses
  the tree.

  With `--plan` it only forecasts (`coding-loop/FR-357`, `Ops.Land.Plan`):
  it fetches `origin`, tests each branch against `origin/main` and each pair
  of branches with `git merge-tree`, and prints the batches, each branch's
  paths, each conflict and each branch refused with the merge that fixes it.
  It writes no ref and no work tree.

      mix lagrange.land BRANCH... [--name NAME]
      mix lagrange.land BRANCH... --plan
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, branches} = OptionParser.parse!(argv, strict: [name: :string, plan: :boolean])
    if branches == [], do: Mix.raise("usage: mix lagrange.land BRANCH... [--name NAME | --plan]")

    if opts[:plan], do: plan(branches), else: land(branches, opts)
  end

  defp plan(branches) do
    root = Ops.Gates.root()

    case Ops.Land.Plan.run(root, branches) do
      {:ok, plan} -> Mix.shell().info(Ops.Land.Plan.format(plan, root))
      {:error, message} -> Mix.raise("lagrange.land: " <> message)
    end
  end

  defp land(branches, opts) do
    case Ops.Land.run(Ops.Gates.root(), branches, opts) do
      {:ok, push} -> Mix.shell().info("lagrange.land: green; push with:\n  " <> push)
      {:error, message} -> Mix.raise("lagrange.land: " <> message)
    end
  end
end
