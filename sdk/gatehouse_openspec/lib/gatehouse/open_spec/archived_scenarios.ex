defmodule Gatehouse.OpenSpec.ArchivedScenarios do
  @moduledoc """
  At archive, a scenario test is promoted or accounted for. Once a change is
  archived its scenario tests stop running, so each opens with a
  `# promoted-to: <path>` line naming the live test that carries its
  behaviour, and the path exists (`testing/FR-023`). A dangling pointer whose
  target git records as renamed is repaired by
  `Gatehouse.OpenSpec.PromotedPointers.fix/2`.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.PromotedPointers

  @impl true
  def findings(root) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]

    unmarked =
      for path <-
            root |> Path.join(PromotedPointers.pattern(dir)) |> Path.wildcard() |> Enum.sort(),
          PromotedPointers.target(path) == nil,
          do: %Finding{
            rule: "archived scenarios",
            file: Path.relative_to(path, root),
            message:
              "no `# promoted-to:` line; put one at the top naming the live test that grades its behaviour"
          }

    dangling =
      for %{file: file, target: target} <- PromotedPointers.stale(root, dir),
          do: %Finding{
            rule: "archived scenarios",
            file: file,
            message:
              "promoted to #{target}, which does not exist; a renamed target is repointed by the fix, a deleted one needs a person"
          }

    unmarked ++ dangling
  end
end
