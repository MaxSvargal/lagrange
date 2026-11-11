defmodule Mix.Tasks.Lagrange.Canary do
  @shortdoc "Builds each product of ops/canary.exs against this Lagrange checkout"
  @moduledoc """
  Clones each product of `ops/canary.exs` under `tmp/canary/` and runs `mix
  deps.get` and `mix compile --warnings-as-errors` there, then `mix precommit
  --all` and `mix test` whatever the other returned, with `LAGRANGE_PATH` set
  to this checkout, printing one `ok|fail|skipped PRODUCT STEP` line per
  product with every failed step and the Lagrange commit (`testing/FR-295`).

  `--after-push SHA` is the run `packages/gatehouse/priv/githooks/pre-push` starts after a push to
  `main`: it waits for `origin`'s `main` to be `SHA`, then builds the
  non-blocking products at `SHA` and writes a `canary` ledger row
  (`Ops.Canary.after_push/3`). `--since` is the remote's `main` before the
  push.

      mix lagrange.canary
      mix lagrange.canary --json
      mix lagrange.canary --after-push SHA [--since SHA]
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} =
      OptionParser.parse!(argv, strict: [json: :boolean, after_push: :string, since: :string])

    root = Ops.Gates.root()

    if opts[:after_push] do
      Ops.Canary.after_push(root, opts[:after_push], since: opts[:since])
    else
      results = Ops.Canary.run(Ops.Canary.products(root), root, Path.join(root, "tmp/canary"))

      if opts[:json],
        do: Mix.shell().info(JSON.encode!(results)),
        else: for(result <- results, do: Mix.shell().info(Ops.Canary.line(result)))
    end
  end
end
