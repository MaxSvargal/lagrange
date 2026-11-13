defmodule Mix.Tasks.Lagrange.Land do
  @shortdoc "Lands branches onto origin/main: plans batches, gates each, pushes with --push"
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

  With `--batch NAME` it lands the planned batches in one command
  (`coding-loop/FR-359`, `Ops.Land.Batch`): each batch merges in a throwaway
  detached worktree, rehearses in one turn, queues its prepush as a heavy
  run and waits on it by id, and imports the pass into this checkout. A red
  batch is bisected and its red lane named. With `--push` it moves `main`
  and `green` by a leased atomic push; without it, it prints that push.
  `--from TARGET:PATH` reads the pass from that checkout over ssh instead of
  the throwaway tree. It never changes this checkout's work tree.

      mix lagrange.land BRANCH... [--name NAME]
      mix lagrange.land BRANCH... --plan
      mix lagrange.land BRANCH... --batch NAME [--push] [--from TARGET:PATH]
  """

  use Mix.Task

  @switches [name: :string, plan: :boolean, batch: :string, push: :boolean, from: :string]
  @usage "usage: mix lagrange.land BRANCH... [--name NAME | --plan | --batch NAME [--push] [--from TARGET:PATH]]"

  @impl Mix.Task
  def run(argv) do
    {opts, branches} = OptionParser.parse!(argv, strict: @switches)
    if branches == [], do: Mix.raise(@usage)

    cond do
      opts[:plan] -> plan(branches)
      opts[:batch] -> batch(branches, opts)
      opts[:push] || opts[:from] -> Mix.raise("--push and --from need --batch NAME\n" <> @usage)
      true -> land(branches, opts)
    end
  end

  defp plan(branches) do
    root = Ops.Gates.root()

    case Ops.Land.Plan.run(root, branches) do
      {:ok, plan} -> Mix.shell().info(Ops.Land.Plan.format(plan, root))
      {:error, message} -> Mix.raise("lagrange.land: " <> message)
    end
  end

  defp batch(branches, opts) do
    from =
      case opts[:from] && String.split(opts[:from], ":", parts: 2) do
        nil -> nil
        [target, path] when target != "" and path != "" -> %{target: target, path: path}
        _ -> Mix.raise("--from takes TARGET:PATH, got #{inspect(opts[:from])}")
      end

    run_opts = [batch: opts[:batch], push: opts[:push] == true, from: from]

    case Ops.Land.Batch.run(Ops.Gates.root(), branches, run_opts) do
      {:ok, outcome} -> Mix.shell().info("lagrange.land: " <> Ops.Land.Batch.format(outcome))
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
