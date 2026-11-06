if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule LagrangeGen.RestatedDeps.Check do
    @moduledoc """
    `LagrangeGen.RestatedDeps` as a `Gatehouse.Check` a product names in its
    gates (`platform/FR-105`): a pinned restatement fails the step, a hex one
    is reported. The Lagrange packages are `RestatedDeps.framework/2` over the
    resolved dependencies, the ones that hold an `api.snapshot` (`platform/FR-131`).
    """
    @moduledoc tier: :public
    @behaviour Gatehouse.Check

    alias LagrangeGen.RestatedDeps

    @impl Gatehouse.Check
    def blocking?, do: false

    @impl Gatehouse.Check
    def findings(root) do
      framework = RestatedDeps.framework(root, RestatedDeps.resolved(Mix.Project.deps_paths()))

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
