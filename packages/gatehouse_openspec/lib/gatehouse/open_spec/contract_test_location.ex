defmodule Gatehouse.OpenSpec.ContractTestLocation do
  @moduledoc """
  A contract test the change it grades could edit is a grader the graded
  party owns: each lives under its change's `contract/` directory. The
  `misfiled_contracts:` globs name where a misfiled one would sit;
  `tolerated_contracts:` is a ratchet, and an entry naming a missing file
  is itself a finding. This checks location only.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    tolerated = settings[:tolerated_contracts]

    contract =
      Path.join(Gatehouse.OpenSpec.Tree.changes_dir(settings[:root]), "<change>/contract") <> "/"

    present =
      settings[:misfiled_contracts]
      |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
      |> Enum.map(&Path.relative_to(&1, root))
      |> Enum.uniq()
      |> Enum.sort()

    misfiled =
      for path <- present -- tolerated,
          do: %Finding{
            rule: "contract test location",
            file: path,
            message: "a contract test its change could edit; move it to #{contract}"
          }

    stale =
      for path <- tolerated -- present,
          do: %Finding{
            rule: "contract test location",
            file: path,
            message: "is gone; remove it from `tolerated_contracts:`"
          }

    misfiled ++ stale
  end
end
