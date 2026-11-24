defmodule Mix.Tasks.Gatehouse.DepsAudit do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Reports each retired package or advisory that deps.accepted does not name"
  @moduledoc """
  Runs `mix hex.audit` and `mix deps.audit` and reports, with its fix, each
  finding `deps.accepted` does not name (`testing/FR-297`): an update of a
  third-party package never blocks a release. A `deps.accepted` row without a
  package and a reason fails; stale rows and an unreachable feed are
  reported.

      mix gatehouse.deps_audit
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    report = Gatehouse.DepsAudit.run(Gatehouse.Config.root())

    for line <- report.advisories ++ report.reported,
        do: Mix.shell().info([:yellow, "  reported: " <> line])

    case report.failing do
      [] ->
        Mix.shell().info(
          "deps.audit: #{length(report.advisories)} to update when convenient, #{report.accepted} accepted"
        )

        Gatehouse.Gates.reported(report.advisories ++ report.reported)

      failing ->
        Mix.raise("deps.audit:\n" <> Enum.map_join(failing, "\n", &("  " <> &1)))
    end
  end
end
