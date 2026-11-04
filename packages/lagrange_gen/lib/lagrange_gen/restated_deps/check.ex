if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule LagrangeGen.RestatedDeps.Check do
    @moduledoc """
    `LagrangeGen.RestatedDeps` as a `Gatehouse.Check` a product names in its
    gates (`platform/FR-105`): a pinned restatement fails the step, a hex one
    is reported. The Lagrange packages are the resolved dependencies that hold
    an `api.snapshot`.
    """
    @moduledoc tier: :public
    @behaviour Gatehouse.Check

    alias LagrangeGen.RestatedDeps

    @impl Gatehouse.Check
    def blocking?, do: false

    @impl Gatehouse.Check
    def findings(root) do
      framework =
        for {_app, path} <- Mix.Project.deps_paths(),
            File.regular?(Path.join(path, "api.snapshot")),
            into: %{},
            do: {Path.basename(path), File.read!(Path.join(path, "mix.exs"))}

      for restated <- RestatedDeps.restatements(root, framework) do
        struct(Gatehouse.Finding,
          file: restated.file,
          line: restated.line,
          message: RestatedDeps.message(restated),
          blocking: RestatedDeps.blocking?(restated)
        )
      end
    end
  end
end
