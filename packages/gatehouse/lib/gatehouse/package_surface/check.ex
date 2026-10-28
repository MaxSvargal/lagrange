defmodule Gatehouse.PackageSurface.Check do
  @moduledoc "Each package's surface past its baseline and ceiling, reported; a stale row fails (`platform/FR-040`, `testing/FR-059`, `testing/FR-303`)."
  @behaviour Gatehouse.Check

  alias Gatehouse.PackageSurface

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    for package <- PackageSurface.packages(root),
        uses = PackageSurface.uses(PackageSurface.consumer_roots(package, root), package),
        {blocking, problem} <-
          Enum.map(PackageSurface.problems(package, uses), &{false, &1}) ++
            Enum.map(PackageSurface.stale(package, uses), &{true, &1}) do
      %Gatehouse.Finding{
        rule: "package_surface",
        file: Path.relative_to(package, root),
        message: problem,
        blocking: blocking
      }
    end
  end
end
