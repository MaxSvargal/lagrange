defmodule Mix.Tasks.Lagrange.Land do
  @shortdoc "Lands branches onto origin/main: plans batches, gates each, pushes with --push"
  @moduledoc """
  Lands BRANCH... up to the push through `Ops.Land` (`coding-loop/FR-249`):
  a `land/NAME` worktree from `origin/main` beside the main checkout, each
  branch merged with `git merge --no-edit` as the orchestrator,
  `origin/main` merged in, one `mix check`, and one more merge and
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
  detached worktree, runs the checks `derived:` in `.gatehouse.exs` declares
  (`coding-loop/FR-440`), queues its prepush as a heavy run and waits on it by
  id, and imports the pass into this checkout. A red
  batch is bisected and its red lane named. With `--push` it moves `main`
  and `green` by a leased atomic push; without it, it prints that push.
  `--from TARGET:PATH` reads the pass from that checkout over ssh instead of
  the throwaway tree. It never changes this checkout's work tree.

  With `--prepush SHORT` or `--train BRANCH` it lands a train the loop host
  already proved (`coding-loop/FR-649`, `Ops.Land.Host`): it waits on the
  host run named by `handback:`, refuses unless it is green, imports the
  pass and its records patch in a throwaway worktree, records it in this
  checkout's ledger and, with `--push`, moves the refs `land: [publish:]`
  declares by leased pushes through the hooks. A rerun is idempotent.

      mix lagrange.land BRANCH... [--name NAME]
      mix lagrange.land BRANCH... --plan
      mix lagrange.land BRANCH... --batch NAME [--push] [--from TARGET:PATH]
      mix lagrange.land --prepush SHORT | --train BRANCH [--push]
  """

  use Mix.Task

  @switches [
    name: :string,
    plan: :boolean,
    batch: :string,
    push: :boolean,
    from: :string,
    prepush: :string,
    train: :string
  ]
  @usage "usage: mix lagrange.land BRANCH... [--name NAME | --plan | --batch NAME [--push] [--from TARGET:PATH]]\n" <>
           "       mix lagrange.land --prepush SHORT | --train BRANCH [--push]"

  @impl Mix.Task
  def run(argv) do
    {opts, branches} = OptionParser.parse!(argv, strict: @switches)
    hosted = opts[:prepush] || opts[:train]
    if branches == [] and hosted == nil, do: Mix.raise(@usage)

    cond do
      hosted && (branches != [] || (opts[:prepush] && opts[:train])) -> Mix.raise(@usage)
      opts[:prepush] -> host({:prepush, opts[:prepush]}, opts)
      opts[:train] -> host({:train, opts[:train]}, opts)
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

  # `coding-loop/FR-649`: the host, path and remote of `handback:`, the refs of
  # `land: [publish:]`.
  defp host(run, opts) do
    root = Ops.Gates.root()

    host =
      case Gatehouse.Handback.loop_host(root) do
        {:ok, nil} ->
          Mix.raise("lagrange.land: no loop host; set handback: [host:, path:] in .gatehouse.exs")

        {:ok, host} ->
          host

        {:error, message} ->
          Mix.raise("lagrange.land: " <> message)
      end

    publish = Keyword.get(Gatehouse.Config.section(:land, root), :publish)

    case Ops.Land.Host.run(root, run, host: host, publish: publish, push: opts[:push] == true) do
      {:ok, outcome} -> Mix.shell().info("lagrange.land: " <> Ops.Land.Host.format(outcome))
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
