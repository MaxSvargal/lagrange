defmodule Ops.KitSurface do
  @moduledoc """
  The test kit's declared surface (`testing/FR-055`): each `@surface` row of
  `LagrangeTestKit` and of each package's `Lagrange.TestKit.Test` has a doc, an
  example and a practice anchor, the hygiene rules name only surface
  entries, a product test calls nothing internal to the kit, and the kit's
  README table is generated from the rows.
  """

  alias Gatehouse.PackageSurface

  @root Path.expand("../..", __DIR__)
  @kit_dir "packages/lagrange_test_kit"
  @practices_doc "docs/agents/testing-practices.md"
  @readme_start "<!-- surface:start -->"
  @readme_end "<!-- surface:end -->"
  @kit_call ~r/\b(LagrangeTestKit(?:\.[A-Z]\w*)*)\.([a-z_]\w*[!?]?)/
  @kit_use ~r/\buse\s+(LagrangeTestKit(?:\.[A-Z]\w*)+)/
  @any_kit_call ~r/\b((?:[A-Z]\w*\.)*\w*TestKit(?:\.[A-Z]\w*)*)(?:\.([a-z_]\w*[!?]?))?/

  @doc """
  The findings of the test kit's surface check (`testing/FR-055`), each
  `%{file, line, message}`. Options: `root:`, `kit:` (the package),
  `hygiene:` (the file of `LagrangeGen.TestHygiene` rows, `nil` to skip),
  `practices:` (the page whose `{#anchor}`s rows name, `nil` to skip) and
  `added:` (`{file, line, text}` lines a diff adds; read from git when absent).
  """
  @spec kit(keyword()) :: [%{file: String.t(), line: pos_integer() | nil, message: String.t()}]
  def kit(opts \\ []) do
    root = Keyword.get(opts, :root, @root)
    kit = Keyword.get(opts, :kit, Path.join(root, @kit_dir))
    hygiene = Keyword.get_lazy(opts, :hygiene, fn -> hygiene_file(root) end)
    practices = Keyword.get(opts, :practices, Path.join(root, @practices_doc))
    added = Keyword.get_lazy(opts, :added, fn -> added_lines(root) end)
    source = Path.join(kit, "lib/lagrange_test_kit.ex")

    case surface_rows(source) do
      nil ->
        []

      rows ->
        rows = rows ++ package_kit_rows(root)

        definitions = kit_definitions(kit)
        file = relative(source, root)

        entry_findings(rows, {definitions, kit, root}, practices, file) ++
          hygiene_findings(hygiene, rows, root) ++
          added_findings(added, rows) ++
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

  defp location(%{file: file, line: nil}), do: file
  defp location(%{file: file, line: line}), do: "#{file}:#{line}"

  defp package_kit_rows(root) do
    for source <- Path.wildcard(Path.join(root, "packages/*/lib/lagrange/test_kit/test.ex")),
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

  defp hygiene_file(root) do
    root
    |> Path.join("{apps,packages}/*/lib/**/test_hygiene.ex")
    |> Path.wildcard()
    |> List.first()
  end

  defp hygiene_findings(nil, _rows, _root), do: []

  defp hygiene_findings(path, rows, root) do
    {_ast, rules} =
      path
      |> PackageSurface.parse()
      |> Macro.prewalk([], fn
        {:%{}, _, pairs} = node, acc when is_list(pairs) ->
          if Keyword.keyword?(pairs) and is_binary(pairs[:instead]) and is_atom(pairs[:name]),
            do: {node, [{pairs[:name], pairs[:instead]} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    for {rule, instead} <- Enum.reverse(rules),
        not on_surface?(instead, rows),
        do: %{
          file: relative(path, root),
          line: nil,
          message:
            "hygiene rule #{inspect(rule)} names #{instead} instead, which is not on the kit's surface"
        }
  end

  defp on_surface?("@tag " <> tag, rows),
    do:
      Enum.any?(rows, &(&1.entry == {:tag, tag |> String.trim_leading(":") |> String.to_atom()}))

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

  defp added_findings(added, rows) do
    for {file, line, text} <- added,
        product_test?(file),
        {module, call} <- kit_calls(text),
        not called_on_surface?(module, call, rows),
        do: %{
          file: file,
          line: line,
          message:
            "#{module}#{if call, do: ".#{call}"} is internal to the test kit; use #{suggest(call, rows)}"
        }
  end

  defp product_test?(file), do: file =~ ~r{^apps/[^/]+/test/.*_test\.exs$}

  defp kit_calls(text) do
    calls = for [_, module, name] <- Regex.scan(@kit_call, text), do: {module, name}
    uses = for [_, module] <- Regex.scan(@kit_use, text), do: {module, nil}
    calls ++ uses
  end

  defp called_on_surface?(module, nil, rows),
    do: Enum.any?(rows, &(&1.entry == {:use, Module.concat([module])}))

  defp called_on_surface?(module, name, rows) do
    Enum.any?(rows, fn
      %{entry: {entry_module, entry_name, _arity}} when is_atom(entry_module) ->
        inspect(entry_module) == module and Atom.to_string(entry_name) == name

      _row ->
        false
    end)
  end

  defp suggest(call, rows) do
    rows
    |> Enum.filter(&match?(%{entry: {module, _, _}} when module != :use, &1))
    |> Enum.sort_by(&(-String.jaro_distance(to_string(call), Atom.to_string(elem(&1.entry, 1)))))
    |> Enum.take(3)
    |> Enum.map_join(" or ", &entry_name(&1.entry))
  end

  defp added_lines(root) do
    case System.cmd("git", ["diff", "HEAD", "--unified=0", "--no-color", "--", "apps/*/test/*"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {diff, 0} -> diff |> parse_diff() |> unrenamed()
      _failed -> []
    end
  end

  defp parse_diff(diff) do
    {lines, _state} =
      diff
      |> String.split("\n")
      |> Enum.flat_map_reduce({nil, 0}, fn
        "+++ b/" <> file, {_file, _line} ->
          {[], {file, 0}}

        "--- " <> _, state ->
          {[], state}

        "@@" <> _ = hunk, {file, _line} ->
          [_, start] = Regex.run(~r/\+(\d+)/, hunk)
          {[], {file, String.to_integer(start)}}

        "+" <> text, {file, line} when not is_nil(file) ->
          {[{file, line, text}], {file, line + 1}}

        "-" <> text, {file, _line} = state when not is_nil(file) ->
          {[{file, :removed, text}], state}

        _other, state ->
          {[], state}
      end)

    lines
  end

  defp unrenamed(lines) do
    {removed, added} = Enum.split_with(lines, &match?({_, :removed, _}, &1))

    before =
      MapSet.new(for {file, :removed, text} <- removed, key <- kit_keys(text), do: {file, key})

    Enum.reject(added, fn {file, _line, text} ->
      keys = kit_keys(text)
      keys != [] and Enum.all?(keys, &MapSet.member?(before, {file, &1}))
    end)
  end

  defp kit_keys(text) do
    for [_, module | name] <- Regex.scan(@any_kit_call, text),
        do: {String.replace(module, ~r/^[\w.]*TestKit\.?/, ""), name}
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
