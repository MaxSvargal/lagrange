defmodule Ops.KitSurface do
  @moduledoc """
  The test kit's declared surface (`testing/FR-055`): each `@surface` row of
  `LagrangeTestKit` and of each package's `Lagrange.TestKit.Test` has a doc, an
  example and a practice anchor, each name it replaces is a hygiene rule
  (`testing/FR-1537`), the hygiene rules name only surface entries, and
  the kit's README table is generated from the rows.
  """

  alias Gatehouse.PackageSurface

  @root Path.expand("../..", __DIR__)
  @kit_dir "packages/lagrange_test_kit"
  @practices_doc "docs/agents/testing-practices.md"
  @readme_start "<!-- surface:start -->"
  @readme_end "<!-- surface:end -->"

  @doc """
  The findings of the test kit's surface check (`testing/FR-055`), each
  `%{file, line, message}`. Options: `root:`, `kit:` (the package),
  `hygiene:` (the rows module, or a file of row literals, `nil` to skip; by
  default the `rows:` of `source_rules: [hygiene:]` in the root's
  `.gatehouse.exs`) and
  `practices:` (the page whose `{#anchor}`s rows name, `nil` to skip).
  """
  @spec kit(keyword()) :: [%{file: String.t(), line: pos_integer() | nil, message: String.t()}]
  def kit(opts \\ []) do
    root = Keyword.get(opts, :root, @root)
    kit = Keyword.get(opts, :kit, Path.join(root, @kit_dir))
    hygiene = Keyword.get_lazy(opts, :hygiene, fn -> configured_rows(root) end)
    practices = Keyword.get(opts, :practices, Path.join(root, @practices_doc))
    source = Path.join(kit, "lib/lagrange_test_kit.ex")

    case surface_rows(source) do
      nil ->
        []

      rows ->
        rows = rows ++ package_kit_rows(root)

        definitions = kit_definitions(kit)
        file = relative(source, root)

        entry_findings(rows, {definitions, kit, root}, practices, file) ++
          hygiene_findings(hygiene, rows, file, root) ++
          readme_findings(kit, rows, root)
    end
  end

  @doc "Raises `Mix.Error` naming every finding of `kit/1`."
  @spec check_kit(keyword()) :: :ok
  def check_kit(opts \\ []) do
    case kit(opts) do
      [] ->
        :ok

      findings ->
        Mix.raise(
          "The test kit's surface (testing/FR-055):\n" <>
            Enum.map_join(findings, "\n", &"  #{location(&1)}: #{&1.message}")
        )
    end
  end

  @doc "The `package_surface` step's kit half: `check_kit/1`, then a line saying it holds."
  @spec main() :: :ok
  def main do
    check_kit()
    Mix.shell().info("package_surface: the test kit's surface holds")
  end

  @doc "The kit README's surface table, generated from `rows`."
  @spec kit_table([map()]) :: String.t()
  def kit_table(rows) do
    header = "| Entry | Practice | Replaces | Example |\n| --- | --- | --- | --- |\n"

    header <>
      Enum.map_join(rows, "", fn row ->
        replaces = Enum.map_join(row.replaces, ", ", &"`#{&1}`")
        "| `#{entry_name(row.entry)}` | #{row.practice} | #{replaces} | `#{row.example}` |\n"
      end)
  end

  @doc "Rewrites the surface table in the kit's README from its rows."
  @spec write_kit_readme(Path.t()) :: :ok
  def write_kit_readme(root \\ @root) do
    kit = Path.join(root, @kit_dir)
    readme = Path.join(kit, "README.md")
    rows = surface_rows(Path.join(kit, "lib/lagrange_test_kit.ex")) ++ package_kit_rows(root)
    File.write!(readme, with_table(File.read!(readme), kit_table(rows)))
  end

  @doc "The modules the `@surface` rows of `source` name, by a call or a `use`."
  @spec surface_modules(Path.t()) :: [module()]
  def surface_modules(source) do
    for %{entry: entry} <- surface_rows(source) || [],
        module = entry_module(entry),
        module != nil,
        uniq: true,
        do: module
  end

  defp entry_module({:use, module}), do: module
  defp entry_module({module, _name, _arity}), do: module
  defp entry_module(_entry), do: nil

  defp location(%{file: file, line: nil}), do: file
  defp location(%{file: file, line: line}), do: "#{file}:#{line}"

  defp package_kit_rows(root) do
    for source <- Path.wildcard(Path.join(root, "packages/*/test_kit/lagrange/test_kit/test.ex")),
        kit = source |> Path.relative_to(root) |> Path.split() |> Enum.take(2) |> Path.join(),
        row <- surface_rows(source) || [],
        do: Map.put(row, :kit, kit)
  end

  defp surface_rows(source) do
    with true <- File.regular?(source),
         ast when not is_nil(ast) <- PackageSurface.parse(source),
         {:ok, literal} <- surface_literal(ast) do
      {rows, _binding} = Code.eval_quoted(literal)
      rows
    else
      _ -> nil
    end
  end

  defp surface_literal(ast) do
    {_ast, found} =
      Macro.prewalk(ast, nil, fn
        {:@, _, [{:surface, _, [literal]}]} = node, nil -> {node, {:ok, literal}}
        node, found -> {node, found}
      end)

    found || :error
  end

  defp kit_definitions(kit) do
    kit
    |> PackageSurface.lib_files()
    |> Enum.flat_map(fn path -> path |> PackageSurface.parse() |> kit_modules([]) end)
  end

  defp kit_modules({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix) do
    module = Module.concat(prefix ++ parts)
    statements = block(body)

    moduledoc? =
      Enum.any?(statements, fn
        {:@, _, [{:moduledoc, _, [false]}]} -> false
        {:@, _, [{:moduledoc, _, [_doc]}]} -> true
        _ -> false
      end)

    {defs, _pending} =
      Enum.flat_map_reduce(statements, nil, fn
        {:@, _, [{:doc, _, [false]}]}, _pending ->
          {[], :hidden}

        {:@, _, [{:doc, _, [_doc]}]}, _pending ->
          {[], :doc}

        {definer, _, [head | _]}, pending when definer in [:def, :defmacro, :defdelegate] ->
          case PackageSurface.signature(head) do
            {name, min, max} -> {[{:def, module, name, min, max, pending}], nil}
            nil -> {[], nil}
          end

        {:defmodule, _, _} = nested, pending ->
          {kit_modules(nested, prefix ++ parts), pending}

        _other, pending ->
          {[], pending}
      end)

    [{:module, module, moduledoc?} | defs]
  end

  defp kit_modules({_, _, args}, prefix) when is_list(args),
    do: Enum.flat_map(args, &kit_modules(&1, prefix))

  defp kit_modules(list, prefix) when is_list(list),
    do: Enum.flat_map(list, &kit_modules(&1, prefix))

  defp kit_modules({_key, value}, prefix), do: kit_modules(value, prefix)

  defp kit_modules(_leaf, _prefix), do: []

  defp block({:__block__, _, statements}), do: statements
  defp block(statement), do: [statement]

  defp entry_findings(rows, {definitions, kit, root}, practices, file) do
    anchors = if practices && File.regular?(practices), do: File.read!(practices)

    Enum.flat_map(rows, fn row ->
      name = entry_name(row.entry)

      {definitions, kit} =
        if row[:kit],
          do: {kit_definitions(Path.join(root, row.kit)), Path.join(root, row.kit)},
          else: {definitions, kit}

      doc =
        if documented?(row, definitions), do: [], else: ["#{name} has no doc"]

      example =
        if File.regular?(Path.join(kit, row.example)),
          do: [],
          else: ["#{name} has no example: #{row.example} does not exist"]

      practice =
        if is_nil(anchors) or anchors =~ "{##{row.practice}}",
          do: [],
          else: ["#{name} names practice #{row.practice}, which has no {##{row.practice}} anchor"]

      for message <- doc ++ example ++ practice, do: %{file: file, line: nil, message: message}
    end)
  end

  defp documented?(%{entry: {:use, module}}, definitions),
    do: {:module, module, true} in definitions

  defp documented?(%{entry: {:tag, _tag}} = row, definitions),
    do: {:module, row[:doc], true} in definitions

  defp documented?(%{entry: {module, name, arity}}, definitions) do
    Enum.any?(definitions, fn
      {:def, ^module, ^name, min, max, :doc} -> arity in min..max//1
      _ -> false
    end)
  end

  defp entry_name({:use, module}), do: "use #{inspect(module)}"
  defp entry_name({:tag, tag}), do: "@tag #{inspect(tag)}"
  defp entry_name({module, name, arity}), do: "#{inspect(module)}.#{name}/#{arity}"

  defp configured_rows(root) do
    case Gatehouse.Config.section(:source_rules, root)[:hygiene] do
      hygiene when is_list(hygiene) -> hygiene[:rows]
      _none -> nil
    end
  end

  defp hygiene_findings(nil, _rows, _file, _root), do: []

  defp hygiene_findings(hygiene, rows, file, root) do
    {rules, rules_file} = hygiene_rules(hygiene, root)
    rule_findings(rules, rows, rules_file) ++ replaces_findings(rules, rows, file, rules_file)
  end

  defp hygiene_rules(module, _root) when is_atom(module) do
    {for(rule <- module.rules(), do: {rule.name, rule.instead, rule[:kit]}), inspect(module)}
  end

  defp hygiene_rules(path, root) do
    {_ast, rules} =
      path
      |> PackageSurface.parse()
      |> Macro.prewalk([], fn
        {:%{}, _, pairs} = node, acc when is_list(pairs) ->
          if Keyword.keyword?(pairs) and is_binary(pairs[:instead]) and is_atom(pairs[:name]),
            do: {node, [{pairs[:name], pairs[:instead], pairs[:kit]} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    {Enum.reverse(rules), relative(path, root)}
  end

  # testing/FR-1537: every name a row replaces is a rule of the rule set.
  defp replaces_findings(rules, rows, file, rules_file) do
    names = MapSet.new(rules, &elem(&1, 0))

    for row <- rows,
        name <- Map.get(row, :replaces, []),
        name not in names,
        do: %{
          file: row_file(row, file),
          line: nil,
          message:
            "#{entry_name(row.entry)} replaces #{inspect(name)}, which is not a rule of #{rules_file}"
        }
  end

  defp row_file(%{kit: kit}, _file), do: Path.join(kit, "test_kit/lagrange/test_kit/test.ex")
  defp row_file(_row, file), do: file

  defp rule_findings(rules, rows, file) do
    for {rule, instead, kit} <- rules,
        kit != false,
        not replaced?(rule, rows),
        not on_surface?(instead, rows),
        do: %{
          file: file,
          line: nil,
          message:
            "hygiene rule #{inspect(rule)} names #{instead} instead, which is not on the kit's surface"
        }
  end

  defp replaced?(rule, rows), do: Enum.any?(rows, &(rule in Map.get(&1, :replaces, [])))

  defp on_surface?("@tag " <> tag, rows) do
    [name | _value] = tag |> String.trim_leading(":") |> String.split(~r/[:\s]/, parts: 2)
    Enum.any?(rows, &(&1.entry == {:tag, String.to_atom(name)}))
  end

  defp on_surface?("use " <> module, rows),
    do: Enum.any?(rows, &(&1.entry == {:use, Module.concat([module])}))

  defp on_surface?(instead, rows) do
    case Regex.run(~r/^(?:(.+)\.)?([a-z_]\w*[!?]?)\/(\d+)$/, instead) do
      [_, qualifier, name, arity] ->
        arity = String.to_integer(arity)

        Enum.any?(rows, fn
          %{entry: {module, entry_name, ^arity}} when is_atom(module) ->
            Atom.to_string(entry_name) == name and
              (qualifier == "" or String.ends_with?(inspect(module), qualifier))

          _row ->
            false
        end)

      nil ->
        false
    end
  end

  defp readme_findings(kit, rows, root) do
    readme = Path.join(kit, "README.md")

    cond do
      not File.regular?(readme) ->
        []

      with_table(File.read!(readme), kit_table(rows)) == File.read!(readme) ->
        []

      true ->
        [
          %{
            file: relative(readme, root),
            line: nil,
            message:
              "its surface table is not generated from LagrangeTestKit.surface/0; " <>
                "run `mix run --no-start -e 'Ops.KitSurface.write_kit_readme()'`"
          }
        ]
    end
  end

  defp with_table(text, table) do
    case String.split(text, [@readme_start, @readme_end]) do
      [before, _old, rest] -> before <> @readme_start <> "\n" <> table <> @readme_end <> rest
      _unmarked -> text <> "\n" <> @readme_start <> "\n" <> table <> @readme_end <> "\n"
    end
  end

  defp relative(path, root), do: Path.relative_to(Path.expand(path), Path.expand(root))
end
