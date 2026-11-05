defmodule Gatehouse.OpenSpec.ArchivedScenarios do
  @moduledoc """
  An archived change's contract tests stop running, so each `test:` under
  `contract/` in its `contract.yaml` is a row of the promotion ledger naming
  the live test that grades its behaviour, here or under an `upstream:` root,
  and no file is left under its `contract/` directory (`testing/FR-080`). A row whose live test git records
  as renamed is repaired by `Gatehouse.OpenSpec.PromotedPointers.fix/2`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{PromotedPointers, Tree}

  @declared ~r/^\s*(?:-\s+)?test:\s*["']?(contract\/[^"'\s#]+)/m

  @impl true
  def findings(root) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]
    archive = Path.join(Tree.changes_dir(dir), "archive")
    ledger = PromotedPointers.ledger(dir)
    {rows, malformed} = root |> PromotedPointers.read(dir) |> Enum.split_with(&is_map/1)
    keys = MapSet.new(rows, &{&1.change, &1.test})

    unrecorded =
      for {change, yaml, test} <- declared(root, archive),
          not MapSet.member?(keys, {change, test}),
          do:
            finding(
              yaml,
              nil,
              "#{change} declares #{test} with no row in #{ledger}; add one naming the live test that grades it"
            )

    broken =
      for {:malformed, line} <- malformed,
          do: finding(ledger, line, "is not `change<TAB>test<TAB>live`")

    roots = [
      root | Enum.map(Gatehouse.OpenSpec.settings(root)[:upstream], &Path.expand(&1, root))
    ]

    dangling =
      for row <- rows,
          not Enum.any?(roots, &File.exists?(Path.join(&1, row.live))),
          do:
            finding(
              ledger,
              row.line,
              "#{row.change} #{row.test} is promoted to #{row.live}, which does not exist; a renamed target is repointed by the fix, a deleted one needs a person"
            )

    orphaned =
      for row <- rows,
          not File.dir?(Path.join([root, archive, row.change])),
          do:
            finding(
              ledger,
              row.line,
              "#{row.change} #{row.test} names an archived change that does not exist"
            )

    duplicated =
      for {{change, test}, [_ | again]} <- Enum.group_by(rows, &{&1.change, &1.test}),
          row <- again,
          do: finding(ledger, row.line, "#{change} #{test} has more than one row")

    left =
      for path <-
            root
            |> Path.join(archive)
            |> Path.join("*/contract/**")
            |> Path.wildcard(match_dot: true)
            |> Enum.filter(&File.regular?/1)
            |> Enum.sort(),
          do:
            finding(
              Path.relative_to(path, root),
              nil,
              "is left under an archived contract/; record its test in #{ledger} and delete the directory"
            )

    unrecorded ++ broken ++ dangling ++ orphaned ++ Enum.sort_by(duplicated, & &1.line) ++ left
  end

  defp declared(root, archive) do
    for yaml <-
          root
          |> Path.join(archive)
          |> Path.join("*/contract.yaml")
          |> Path.wildcard()
          |> Enum.sort(),
        [_, test] <- Regex.scan(@declared, File.read!(yaml)),
        do: {yaml |> Path.dirname() |> Path.basename(), Path.relative_to(yaml, root), test}
  end

  defp finding(file, line, message),
    do: %Finding{rule: "archived scenarios", file: file, line: line, message: message}
end
