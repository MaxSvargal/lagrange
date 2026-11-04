defmodule Gatehouse.OpenSpec.DesignBytes do
  @moduledoc """
  Reports each open change's `design.md` larger than the `design_bytes:`
  limit, naming the file and both sizes (`verification/FR-994`). It never
  blocks, an archived design is not measured, and with no `design_bytes:`
  setting the check finds nothing.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)

    case settings[:design_bytes] do
      nil ->
        []

      limit ->
        for path <-
              root
              |> Path.join(settings[:root])
              |> Path.join("changes/*/design.md")
              |> Path.wildcard()
              |> Enum.sort(),
            size = File.stat!(path).size,
            size > limit,
            do: %Finding{
              rule: "design bytes",
              file: Path.relative_to(path, root),
              message: "#{size} bytes, over the design_bytes: limit of #{limit}"
            }
    end
  end
end
