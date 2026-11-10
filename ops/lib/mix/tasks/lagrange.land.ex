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

      mix lagrange.land BRANCH... [--name NAME]
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, branches} = OptionParser.parse!(argv, strict: [name: :string])
    if branches == [], do: Mix.raise("usage: mix lagrange.land BRANCH... [--name NAME]")

    case Ops.Land.run(Ops.Gates.root(), branches, opts) do
      {:ok, push} -> Mix.shell().info("lagrange.land: green; push with:\n  " <> push)
      {:error, message} -> Mix.raise("lagrange.land: " <> message)
    end
  end
end
