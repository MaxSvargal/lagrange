defmodule Gatehouse.Codemap do
  @moduledoc """
  The codemap's tables, generated from declarations into the build
  directory and printed by `mix gatehouse.brief --codemap`, never committed
  (`testing/FR-301`, `testing/FR-1039`): a
  row per package with its path, its layer and its `mix.exs` description's
  first sentence, and a row per context the `brief:` settings declare with its
  directory, its layer and its module's `@moduledoc` first sentence, read from
  `<lib>/<dir>.ex`, or else `<lib>/<dir>/<dir>.ex`.

  `codemap:` in `.gatehouse.exs` names `doc:`, whose base name the generated
  file takes, and optionally
  `packages:`, a glob of package directories, and `layers:`, the layer file.
  Every fact is read from source, so the table needs no compiled code.
  """

  alias Gatehouse.{Brief, Config}
  alias Gatehouse.Graph.Layers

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

  @doc "The codemap's tables under `root`, generated from its declarations."
  @spec text(Path.t()) :: String.t()
  def text(root \\ Config.root()), do: root |> rows() |> table()

  # Where `mix gatehouse.codemap` writes the tables under `root`: the build directory.
  defp generated(root) do
    doc = Config.section(:codemap, root)[:doc] || "codemap.md"
    Path.join([root, "_build", "docs", Path.basename(doc)])
  end

  @doc """
  `mix gatehouse.codemap [--write]` over `root`: writes the tables to the
  build directory. `--write` is accepted and changes nothing.
  """
  def main(_argv, root \\ Config.root()) do
    Config.section(:codemap, root)[:doc] ||
      Mix.raise("gatehouse.codemap: no `codemap: [doc: path]` in .gatehouse.exs")

    path = generated(root)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text(root))

    Mix.shell().info(
      "codemap: wrote #{Path.relative_to(path, root)}; `mix gatehouse.brief --codemap` prints it"
    )
  end
end
