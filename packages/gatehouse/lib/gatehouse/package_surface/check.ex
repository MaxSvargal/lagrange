defmodule Gatehouse.PackageSurface.Check do
  @moduledoc "Each package's surface past its baseline and ceiling, and its OS env reads, reported; a stale row or an unhidden own-package function fails (`platform/FR-040`, `testing/FR-059`, `testing/FR-291`, `testing/FR-292`, `testing/FR-303`, `testing/FR-305`)."
  @behaviour Gatehouse.Check

  alias Gatehouse.PackageSurface

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    exempt = PackageSurface.os_env_exempt(root)
    rule = PackageSurface.old_name_rule(root)

    for {package, uses} <- PackageSurface.contexts(root),
        uses = Map.put(uses, :classes, PackageSurface.classes(package, uses)),
        {blocking, problem} <-
          Enum.map(
            PackageSurface.problems(package, uses, exempt) ++
              PackageSurface.old_name_problems(package, rule),
            &{false, &1}
          ) ++
            Enum.map(
              PackageSurface.stale(package, uses) ++ PackageSurface.unhidden(package, uses),
              &{true, &1}
            ) do
      %Gatehouse.Finding{
        rule: "package_surface",
        file: Path.relative_to(package, root),
        message: problem,
        blocking: blocking
      }
    end
  end
end
