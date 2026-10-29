defmodule Gatehouse.Codemap do
  @moduledoc """
  The codemap's table between `<!-- codemap:start -->` and
  `<!-- codemap:end -->`, generated from declarations (`testing/FR-301`): a
  row per package with its path, its layer and its `mix.exs` description's
  first sentence, and a row per context the `brief:` settings declare with its
  directory, its layer and its module's `@moduledoc` first sentence, read from
  `<lib>/<dir>.ex`, or else `<lib>/<dir>/<dir>.ex`.

  `codemap:` in `.gatehouse.exs` names `doc:`, the codemap, and optionally
  `packages:`, a glob of package directories, and `layers:`, the layer file.
  Every fact is read from source, so the table needs no compiled code.
  """

  alias Gatehouse.{Brief, Config}
  alias Gatehouse.Graph.Layers

  @start "<!-- codemap:start -->"
  @stop "<!-- codemap:end -->"

  @type row :: %{name: String.t(), path: String.t(), layer: String.t(), text: String.t()}

  @doc "The package rows and the context rows under `root`."
  @spec rows(Path.t()) :: %{packages: [row()], contexts: [row()]}
  def rows(root \\ Config.root()) do
    section = Config.section(:codemap, root)
    %{packages: packages(root, section), contexts: contexts(root)}
  end

  defp packages(root, section) do
    layers = layers(root, section[:layers])

    for glob <- List.wrap(section[:packages]),
        dir <- root |> Path.join(glob) |> Path.wildcard() |> Enum.sort(),
        File.regular?(Path.join(dir, "mix.exs")) do
      path = Path.relative_to(dir, root)

      %{
        name: Path.basename(dir),
        path: path,
        layer: layer_text(Layers.layer(path <> "/", layers)),
        text: dir |> Path.join("mix.exs") |> description() |> sentence()
      }
    end
  end

  defp layers(_root, nil), do: []

  defp layers(root, path) do
    {declared, _} = root |> Path.join(path) |> Code.eval_file()
    declared[:layers] || declared
  end

  defp layer_text(:unassigned), do: ""
  defp layer_text(layer), do: to_string(layer)

  defp contexts(root) do
    case Brief.settings(root) do
      {:ok, settings} ->
        namespace = inspect(settings[:namespace])

        for {name, entry} <- settings |> Brief.declaration() |> Enum.sort() do
          {dirs, source} = context_paths(root, settings[:trees], name == namespace, name)

          %{
            name: name,
            path: Enum.join(dirs, ", "),
            layer: layer_text(entry[:layer] || :unassigned),
            text: source |> moduledoc() |> sentence()
          }
        end

      {:error, _names} ->
        []
    end
  end

  defp context_paths(root, trees, true, _name) do
    {Enum.map(trees, &elem(&1, 1)), first_file(root, Enum.map(trees, &(elem(&1, 1) <> ".ex")))}
  end

  defp context_paths(root, trees, false, name) do
    dir = Macro.underscore(name)

    dirs =
      for {_app, lib} <- trees,
          path = Path.join(lib, dir),
          found = Enum.find([path, path <> ".ex"], &File.exists?(Path.join(root, &1))),
          found,
          do: found

    libs = Enum.map(trees, &elem(&1, 1))
    nested = Path.join(dir, Path.basename(dir) <> ".ex")

    {dirs,
     first_file(
       root,
       Enum.map(libs, &Path.join(&1, dir <> ".ex")) ++ Enum.map(libs, &Path.join(&1, nested))
     )}
  end

  defp first_file(root, paths),
    do: paths |> Enum.map(&Path.join(root, &1)) |> Enum.find(&File.regular?/1)

  defp description(file) do
    find(file, fn
      {:description, expr} -> string(expr)
      _ -> nil
    end)
  end

  defp moduledoc(nil), do: nil

  defp moduledoc(file) do
    find(file, fn
      {:@, _, [{:moduledoc, _, [expr]}]} -> string(expr)
      _ -> nil
    end)
  end

  defp find(file, match) do
    {_ast, found} =
      file
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk(nil, fn node, acc -> {node, acc || match.(node)} end)

    found
  end

  defp string(text) when is_binary(text), do: text

  defp string({:<>, _, [left, right]}) do
    with l when is_binary(l) <- string(left), r when is_binary(r) <- string(right), do: l <> r
  end

  defp string({sigil, _, [{:<<>>, _, [text]}, _mods]})
       when sigil in [:sigil_S, :sigil_s] and is_binary(text),
       do: text

  defp string(_expr), do: nil

  defp sentence(nil), do: ""

  defp sentence(text) do
    paragraph =
      text |> String.split(~r/\n\s*\n/, parts: 2) |> hd() |> String.split() |> Enum.join(" ")

    [first] = Regex.run(~r/^.*?[.!?](?=\s|$)/, paragraph) || [paragraph]
    String.replace(first, "|", "\\|")
  end

  @doc "The markdown tables of `rows`: packages, then contexts, each only when it has rows."
  @spec table(%{packages: [row()], contexts: [row()]}) :: String.t()
  def table(rows) do
    [{"Package", rows.packages}, {"Context", rows.contexts}]
    |> Enum.reject(fn {_title, list} -> list == [] end)
    |> Enum.map_join("\n", fn {title, list} ->
      pathed? = not Enum.all?(list, &String.ends_with?(&1.path, "/" <> &1.name))

      head =
        if pathed?,
          do: "| #{title} | Path | Layer | What |\n|---|---|---|---|\n",
          else: "| #{title} | Layer | What |\n|---|---|---|\n"

      head <>
        Enum.map_join(list, "", fn row ->
          path = if pathed?, do: " #{code(row.path)} |", else: ""
          "| `#{row.name}` |#{path} #{row.layer} | #{row.text} |\n"
        end)
    end)
  end

  defp code(""), do: ""
  defp code(path), do: path |> String.split(", ") |> Enum.map_join(", ", &"`#{&1}`")

  @doc "`doc` with its region replaced by `table`."
  @spec write_region(String.t(), String.t()) :: String.t()
  def write_region(doc, table) do
    [head, rest] = String.split(doc, @start <> "\n", parts: 2)
    [_, tail] = String.split(rest, @stop, parts: 2)
    head <> @start <> "\n" <> table <> @stop <> tail
  end

  @doc "`:ok`, or `{:error, problems}` naming each stale row and each missing one."
  @spec check(String.t(), String.t(), String.t()) :: :ok | {:error, [String.t()]}
  def check(doc, table, doc_path \\ "the doc") do
    case region(doc) do
      :error ->
        {:error, ["#{doc_path} has no #{@start} ... #{@stop} region"]}

      {:ok, ^table} ->
        :ok

      {:ok, region} ->
        held = String.split(region, "\n", trim: true)
        fresh = String.split(table, "\n", trim: true)

        {:error,
         Enum.map(held -- fresh, &"stale row: #{&1}") ++
           Enum.map(fresh -- held, &"missing row: #{&1}")}
    end
  end

  defp region(doc) do
    with [_, rest] <- String.split(doc, @start <> "\n", parts: 2),
         [region, _] <- String.split(rest, @stop, parts: 2) do
      {:ok, region}
    else
      _ -> :error
    end
  end

  @doc "`mix gatehouse.codemap [--write]` over `root`."
  def main(argv, root \\ Config.root()) do
    doc_path =
      Config.section(:codemap, root)[:doc] ||
        Mix.raise("gatehouse.codemap: no `codemap: [doc: path]` in .gatehouse.exs")

    path = Path.join(root, doc_path)
    table = root |> rows() |> table()

    if "--write" in argv do
      File.write!(path, write_region(File.read!(path), table))
      Mix.shell().info("codemap: wrote the table in #{doc_path}")
    end

    case check(File.read!(path), table, doc_path) do
      :ok ->
        Mix.shell().info("codemap: #{doc_path} matches the packages and contexts")

      {:error, problems} ->
        Mix.raise("""
        codemap: #{doc_path}'s table differs from the declarations:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: run `mix gatehouse.codemap --write`
        """)
    end
  end
end
