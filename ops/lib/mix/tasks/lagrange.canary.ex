defmodule Mix.Tasks.Lagrange.Canary do
  @shortdoc "Builds each product of ops/canary.exs against this Lagrange checkout"
  @moduledoc """
  Clones each product of `ops/canary.exs` under `tmp/canary/` and runs `mix
  deps.get` and `mix compile --warnings-as-errors` there, then `mix precommit
  --all` and `mix test` whatever the other returned, with `LAGRANGE_PATH` set
  to this checkout, printing one `ok|fail|skipped PRODUCT STEP` line per
  product with every failed step and the Lagrange commit (`testing/FR-295`).

      mix lagrange.canary
      mix lagrange.canary --json
      mix lagrange.canary --landed SHA --host

  `--landed SHA --host` skips the products no host builds by name before any fetch.
  `--landed SHA` builds the non-blocking products at that landed commit, in a detached worktree
  of it, prints each line and ends with `canary-failed: PRODUCT:STEP,...`; a failing product
  does not raise. The blocking products are built by the push gate and not here.
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} =
      OptionParser.parse!(argv, strict: [json: :boolean, landed: :string, host: :boolean])

    root = Ops.Gates.root()

    if sha = opts[:landed], do: landed(root, sha, opts), else: build(root, opts)
  end

  defp landed(root, sha, opts) do
    {_outcome, failed} = Ops.Canary.landed(root, sha, host: opts[:host] || false)
    Mix.shell().info("canary-failed: " <> Enum.join(failed, ","))
  end

  defp build(root, opts) do
    results = Ops.Canary.run(Ops.Canary.products(root), root, Path.join(root, "tmp/canary"))

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(results)),
      else: for(result <- results, do: Mix.shell().info(Ops.Canary.line(result)))
  end
end
