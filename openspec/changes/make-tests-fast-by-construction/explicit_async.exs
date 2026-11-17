# Task 2.2: every test module that uses a kit case (a module whose body uses
# LagrangeTestKit.DataCase or ConnCase) and passes no `async:` gets
# `async: false`, and each tree's `hygiene_sync_no_reason` row of `test.ceiling`
# is written at the count of LagrangeGen.TestHygiene's `sync_no_reason` rule.
#
# Run from the repository root:
#   elixir -pa _build/test/lib/lagrange_gen/ebin \
#     openspec/changes/make-tests-fast-by-construction/explicit_async.exs

change = "make-tests-fast-by-construction"
key = "hygiene_sync_no_reason"
kit = [LagrangeTestKit.DataCase, LagrangeTestKit.ConnCase]

{tracked, 0} =
  System.cmd("git", [
    "ls-files",
    "--",
    ":(glob)packages/*/test/**/*.ex",
    ":(glob)packages/*/test/**/*.exs",
    ":(glob)packages/*/test_fixtures/**/*.ex",
    ":(glob)packages/*/test_fixtures/**/*.exs",
    ":(glob)ops/test/**/*.ex",
    ":(glob)ops/test/**/*.exs"
  ])

files = String.split(tracked, "\n", trim: true)
quoted = fn file -> Code.string_to_quoted(File.read!(file), columns: false) end

alias_of = fn
  {:__aliases__, _, parts} -> if Enum.all?(parts, &is_atom/1), do: Module.concat(parts)
  atom when is_atom(atom) -> atom
  _ -> nil
end

cases =
  for file <- files,
      {:ok, ast} <- [quoted.(file)],
      {_, found} =
        Macro.prewalk(ast, [], fn
          {:defmodule, _, [name, [do: body]]} = node, acc ->
            body_uses =
              case body do
                {:__block__, _, exprs} -> for {:use, _, [used | _]} <- exprs, do: alias_of.(used)
                {:use, _, [used | _]} -> [alias_of.(used)]
                _ -> []
              end

            if Enum.any?(body_uses, &(&1 in kit)),
              do: {node, [alias_of.(name) | acc]},
              else: {node, acc}

          node, acc ->
            {node, acc}
        end),
      name <- found,
      into: MapSet.new(),
      do: name

IO.puts("kit cases: " <> Enum.map_join(Enum.sort(cases), ", ", &inspect/1))

rewritten =
  for file <- files,
      String.ends_with?(file, "_test.exs"),
      {:ok, ast} <- [quoted.(file)],
      {_, lines} =
        Macro.prewalk(ast, [], fn
          {:use, meta, [used | rest]} = node, acc ->
            opts = List.first(rest, [])

            if alias_of.(used) in cases and is_list(opts) and not Keyword.has_key?(opts, :async),
              do: {node, [{meta[:line], inspect(alias_of.(used))} | acc]},
              else: {node, acc}

          node, acc ->
            {node, acc}
        end),
      lines != [] do
    source = String.split(File.read!(file), "\n")

    source =
      Enum.reduce(lines, source, fn {line, name}, source ->
        List.update_at(source, line - 1, fn text ->
          Regex.replace(~r/(use #{Regex.escape(name)})(?=,|\s*$)/, text, "\\1, async: false",
            global: false
          )
        end)
      end)

    File.write!(file, Enum.join(source, "\n"))
    file
  end

IO.puts("rewritten: #{length(rewritten)}")
Enum.each(rewritten, &IO.puts("  " <> &1))

{seams, _} = Code.eval_file("ops/seams.exs")

permitted =
  seams
  |> Map.get("sync_no_reason", [])
  |> Enum.map(fn
    {f, _} -> f
    f -> f
  end)

counts =
  files
  |> Enum.reject(&(&1 in permitted or String.contains?(&1, "/test_fixtures/")))
  |> Enum.flat_map(fn file ->
    for _ <- LagrangeGen.TestHygiene.findings(File.read!(file), [:sync_no_reason]),
        do: file |> Path.split() |> Enum.take(2) |> Path.join()
  end)
  |> Enum.frequencies()

for {tree, count} <- Enum.sort(counts) do
  path = Path.join(tree, "test.ceiling")

  text =
    if File.regular?(path),
      do: File.read!(path),
      else: "# #{tree}'s test-hygiene rows (testing/FR-053).\n"

  row = "#{key} #{count} # change: #{change}"

  text =
    if text =~ ~r/^#{key} /m,
      do: Regex.replace(~r/^#{key} .*$/m, text, row),
      else: String.trim_trailing(text, "\n") <> "\n" <> row <> "\n"

  File.write!(path, text)
  IO.puts("#{path}: #{row}")
end
