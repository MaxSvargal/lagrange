defmodule Mix.Tasks.Gatehouse.DepsAudit do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Fails on a retired package or advisory that deps.accepted does not name"
  @moduledoc """
  Runs `mix hex.audit` and `mix deps.audit` and fails on any finding that
  `deps.accepted` does not name (`testing/FR-297`); stale rows and an
  unreachable feed are reported. Off the base, a finding on a lock row the
  base also holds is printed as a base finding and does not fail
  (`testing/FR-1402`).

      mix gatehouse.deps_audit
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    report = Gatehouse.DepsAudit.run(Gatehouse.Config.root())

    for line <- report.reported, do: Mix.shell().info([:yellow, "  reported: " <> line])
    for line <- report.base, do: Mix.shell().info([:yellow, "  base finding: " <> line])

    case report.failing do
      [] ->
        Mix.shell().info("deps.audit: clean, #{report.accepted} accepted")

        Gatehouse.Gates.reported(
          report.reported ++ Enum.map(report.base, &("base finding: " <> &1))
        )

      failing ->
        Mix.raise("deps.audit:\n" <> Enum.map_join(failing, "\n", &("  " <> &1)))
    end
  end
end
