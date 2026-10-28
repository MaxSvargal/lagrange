defmodule Gatehouse.PackageSurface.Check do
  @moduledoc "Each package's surface past its baseline and ceiling, and its OS env reads, reported (`platform/FR-040`, `testing/FR-059`, `testing/FR-291`, `testing/FR-292`)."
  @behaviour Gatehouse.Check

  alias Gatehouse.PackageSurface

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    exempt = PackageSurface.os_env_exempt(root)
    rule = PackageSurface.old_name_rule(root)

    for package <- PackageSurface.packages(root),
        uses = PackageSurface.uses(PackageSurface.consumer_roots(package, root), package),
        problem <-
          PackageSurface.problems(package, uses, exempt) ++
            PackageSurface.old_name_problems(package, rule) do
      %Gatehouse.Finding{
        rule: "package_surface",
        file: Path.relative_to(package, root),
        message: problem
      }
    end
  end
end
