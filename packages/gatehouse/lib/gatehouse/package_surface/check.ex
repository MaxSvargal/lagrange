defmodule Gatehouse.PackageSurface.Check do
  @moduledoc "Each package's surface past its baseline and ceiling, reported (`platform/FR-040`, `testing/FR-059`)."
  @behaviour Gatehouse.Check

  alias Gatehouse.PackageSurface

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    for package <- PackageSurface.packages(root),
        uses = PackageSurface.uses(PackageSurface.consumer_roots(package, root), package),
        problem <- PackageSurface.problems(package, uses) do
      %Gatehouse.Finding{
        rule: "package_surface",
        file: Path.relative_to(package, root),
        message: problem
      }
    end
  end
end
