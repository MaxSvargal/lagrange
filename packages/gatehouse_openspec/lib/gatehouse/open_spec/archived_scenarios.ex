defmodule Gatehouse.OpenSpec.ArchivedScenarios do
  @moduledoc """
  An archived change's contract tests stop running, so each `test:` under
  `contract/` in its `contract.yaml` is a row of the promotion ledger naming
  the live test that grades its behaviour, here or under an `upstream:` root,
  and no file is left under its `contract/` directory (`testing/FR-080`). A
  row whose test lives upstream names the scenario id it keys, which a test
  here or upstream must key; a path into an upstream whose test keys an id
  fails, naming the id (`testing/FR-943`). A row whose live test git records
  as renamed is repaired by `Gatehouse.OpenSpec.PromotedPointers.fix/2`.
  A key a promoted live test holds may not be held by another test file of
  its suite (`verification/FR-010`): the finding names both and the module
  subject that frees the key.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Contract, PromotedPointers, Tree}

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

    upstreams = Enum.map(Gatehouse.OpenSpec.settings(root)[:upstream], &Path.expand(&1, root))
    roots = [root | upstreams]
    {ids, paths} = Enum.split_with(rows, &PromotedPointers.id?(&1.live))

    keyed =
      if ids == [],
        do: MapSet.new(),
        else: roots |> Enum.map(&PromotedPointers.keyed/1) |> Enum.reduce(&MapSet.union/2)

    unkeyed =
      for row <- ids,
          not MapSet.member?(keyed, row.live),
          do:
            finding(
              ledger,
              row.line,
              "#{row.change} #{row.test} is promoted to #{row.live}, which no test here or upstream keys"
            )

    dangling =
      for row <- paths,
          not Enum.any?(roots, &File.exists?(Path.join(&1, row.live))),
          do:
            finding(
              ledger,
              row.line,
              "#{row.change} #{row.test} is promoted to #{row.live}, which does not exist; a renamed target is repointed by the fix, a deleted one needs a person"
            )

    outside =
      for row <- paths,
          {_upstream, [_ | _] = keys} <- [PromotedPointers.outside(root, upstreams, row)],
          do:
            finding(
              ledger,
              row.line,
              "#{row.change} #{row.test} is promoted to #{row.live}, a path outside this repository; " <>
                "name the scenario id it keys (#{Enum.join(keys, ", ")}): `mix gatehouse.openspec.promoted --rekey`"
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

    contested =
      for {live, key, other, module, name} <- contested(root, rows),
          do:
            finding(
              other,
              nil,
              "#{module} test #{inspect(name)} holds #{key}, which the promoted #{live} holds; " <>
                "a key belongs to one module (`verification/FR-010`): retag it " <>
                "`@tag subject: \"#{module}/#{slug(name)}\"`, or move it into #{live}"
            )

    unrecorded ++
      broken ++
      Enum.sort_by(unkeyed ++ dangling ++ outside, & &1.line) ++
      orphaned ++
      Enum.sort_by(duplicated, & &1.line) ++
      left ++
      contested
  end

  # Each key a promoted live test holds that another test file of its suite
  # holds too, as `{live, key, file, module, test}`.
  defp contested(root, rows) do
    rows
    |> Enum.map(& &1.live)
    |> Enum.uniq()
    |> Enum.filter(&File.regular?(Path.join(root, &1)))
    |> Enum.group_by(&suite/1)
    |> Enum.sort()
    |> Enum.flat_map(fn {dir, lives} ->
      held = suite_keys(root, dir)

      for live <- Enum.sort(lives),
          keys = MapSet.new(keyed(File.read!(Path.join(root, live))), &elem(&1, 0)),
          {other, key, module, name} <- held,
          other != live and MapSet.member?(keys, key),
          do: {live, key, other, module, name}
    end)
  end

  defp suite(live) do
    case String.split(live, "/test/", parts: 2) do
      [app, _] -> Path.join(app, "test")
      [_] -> "test"
    end
  end

  defp suite_keys(root, dir) do
    for file <-
          Gatehouse.SourceRules.listed(root, Path.join(dir, "**/*_test.exs"), excluded: true),
        {key, module, name} <- root |> Path.join(file) |> File.read!() |> keyed(),
        do: {file, key, module, name}
  end

  @module ~r/^\s*defmodule\s+([\w.]+)\s+do\b/
  @test ~r/^\s*test\s+"((?:[^"\\]|\\.)*)"/
  @tag_key ~r/\b(subject|scenario):\s*(\[[^\]]*\]|"[^"]*")/
  @pending ~r/@tag\s+(?::pending\b|pending:\s*true)/
  @string ~r/"([^"]*)"/

  @doc false
  # The keys a test file's tests hold, as `Lagrange.Examples.Overlap` reads
  # them from its tags (`subject` over `scenario`, a `pending` test none):
  # `{key, module, test name}`.
  @spec keyed(String.t()) :: [{String.t(), String.t(), String.t()}]
  def keyed(body) do
    body
    |> String.split("\n")
    |> Enum.reduce({nil, %{}, []}, fn line, {module, tags, acc} ->
      cond do
        match = Regex.run(@module, line, capture: :all_but_first) ->
          {module || hd(match), %{}, acc}

        match = Regex.run(@test, line, capture: :all_but_first) ->
          keys = if tags[:pending], do: [], else: tags["subject"] || tags["scenario"] || []
          {module, %{}, Enum.reduce(keys, acc, &[{&1, module, hd(match)} | &2])}

        String.contains?(line, "@tag ") ->
          tags = if Regex.match?(@pending, line), do: Map.put(tags, :pending, true), else: tags

          {module,
           for(
             [_, name, value] <- Regex.scan(@tag_key, line),
             into: tags,
             do: {name, for([_, key] <- Regex.scan(@string, value), do: key)}
           ), acc}

        true ->
          {module, tags, acc}
      end
    end)
    |> elem(2)
    |> Enum.reverse()
  end

  defp slug(name),
    do: name |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "-") |> String.trim("-")

  defp declared(root, archive) do
    for yaml <-
          root
          |> Path.join(archive)
          |> Path.join("*/contract.yaml")
          |> Path.wildcard()
          |> Enum.sort(),
        test <- declared_tests(File.read!(yaml)),
        do: {yaml |> Path.dirname() |> Path.basename(), Path.relative_to(yaml, root), test}
  end

  # verification/FR-1047: read through the one contract parser, so a
  # flow-style or quoted-key entry declares its test as a block one does.
  defp declared_tests(text) do
    case Contract.parse(text) do
      {:ok, contract} ->
        for %{test: test} <- contract.scenarios, String.starts_with?(test, "contract/"), do: test

      {:error, _} ->
        []
    end
  end

  defp finding(file, line, message),
    do: %Finding{rule: "archived scenarios", file: file, line: line, message: message}
end
