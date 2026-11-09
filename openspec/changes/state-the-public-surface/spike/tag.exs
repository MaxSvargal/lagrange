# Task 2.2: writes `@moduledoc tier: <tier>` under the text moduledoc of each
# module sort.tsv promotes, then checks that every promoted module reads at
# its tier and states it. From the Lagrange root:
#
#     mix run --no-start openspec/changes/state-the-public-surface/spike/tag.exs
alias Gatehouse.Graph.References

sort = Path.join(__DIR__, "sort.tsv")

promoted =
  for line <- File.stream!(sort),
      [module, package, "promote:" <> tier | _] <- [
        String.split(String.trim_trailing(line), "\t")
      ],
      into: %{},
      do: {Module.concat([module]), {package, String.to_atom(tier)}}

defmodule Tag do
  def defined(ast, module), do: find(ast, [], module)

  defp find({d, meta, [{:__aliases__, _, parts}, [do: body]]}, prefix, module)
       when d in [:defmodule, :defprotocol] do
    name = prefix ++ parts
    if Module.concat(name) == module, do: {meta, body}, else: find(body, name, module)
  end

  defp find({:quote, _, _}, _prefix, _module), do: nil
  defp find({l, _, r}, p, m), do: find(l, p, m) || find(r, p, m)
  defp find({l, r}, p, m), do: find(l, p, m) || find(r, p, m)
  defp find(list, p, m) when is_list(list), do: Enum.find_value(list, &find(&1, p, m))
  defp find(_, _, _), do: nil

  def doc_line({_meta, body}) do
    statements =
      case body do
        {:__block__, _, l} -> l
        s -> [s]
      end

    Enum.find_value(statements, fn
      {:@, meta, [{:moduledoc, _, [doc]}]} when doc != false ->
        if not Keyword.keyword?(doc), do: meta[:line]

      _ ->
        nil
    end)
  end

  def after_doc(lines, line) do
    text = Enum.at(lines, line - 1)

    if text =~ ~r/"""|'''/ do
      close =
        Enum.find(line..(length(lines) - 1), &(String.trim(Enum.at(lines, &1)) =~ ~r/^("""|''')/))

      {close + 1, indent(text)}
    else
      {line, indent(text)}
    end
  end

  defp indent(text), do: text |> String.replace(~r/\S.*$/, "")
end

root = File.cwd!()

files =
  for {module, {package, tier}} <- promoted,
      path <- Path.wildcard(Path.join([root, "packages", package, "lib/**/*.ex"])),
      Map.has_key?(References.tiers(path), module),
      module in References.untagged(path),
      reduce: %{} do
    acc -> Map.update(acc, path, [{module, tier}], &[{module, tier} | &1])
  end

for {path, modules} <- files do
  source = File.read!(path)
  ast = Code.string_to_quoted!(source)
  lines = String.split(source, "\n")

  inserts =
    for {module, tier} <- modules,
        found = Tag.defined(ast, module),
        line = Tag.doc_line(found) || raise("#{inspect(module)} in #{path}: no text moduledoc"),
        {at, indent} = Tag.after_doc(lines, line),
        do: {at, "#{indent}@moduledoc tier: #{inspect(tier)}"}

  lines =
    inserts
    |> Enum.sort(:desc)
    |> Enum.reduce(lines, fn {at, text}, acc -> List.insert_at(acc, at, text) end)

  File.write!(path, Enum.join(lines, "\n"))
end

wrong =
  for {path, modules} <- files,
      tiers = References.tiers(path),
      untagged = MapSet.new(References.untagged(path)),
      {module, tier} <- modules,
      tiers[module] != tier or MapSet.member?(untagged, module),
      do: "#{inspect(module)} in #{path}: #{inspect(tiers[module])}"

stated =
  for {module, {package, tier}} <- promoted,
      path <- Path.wildcard(Path.join([root, "packages", package, "lib/**/*.ex"])),
      References.tiers(path)[module] == tier,
      module not in References.untagged(path),
      do: module

missing = Map.keys(promoted) -- stated

IO.puts(
  "tagged #{Enum.sum(Enum.map(files, fn {_, ms} -> length(ms) end))} modules in #{map_size(files)} files"
)

if wrong ++ missing != [],
  do: raise("not at their tier: #{inspect(wrong)}; not found: #{inspect(missing)}")
