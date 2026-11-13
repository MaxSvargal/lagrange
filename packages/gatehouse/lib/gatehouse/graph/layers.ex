defmodule Gatehouse.Graph.Layers do
  @moduledoc """
  The layer map: layers in order, each with path prefixes, or keyed by name
  to its prefixes (one product per key). A prefix ending in `/` covers its
  directory and any other path one file; the longest matching prefix
  decides, and a file none covers is `:unassigned` (`verification/FR-067`).
  """
  @moduledoc tier: :public

  @doc "The layer of `file` under `layers`."
  def layer(file, layers), do: file |> owner(layers) |> elem(0)

  @doc "`{layer, key}` of `file`: its layer and, in a keyed layer, the key; `{:unassigned, nil}` when none covers it."
  def owner(file, layers) do
    for {layer, entry} <- layers,
        {key, paths} <- entries(entry),
        path <- paths,
        covers?(path, file) do
      {String.length(path), {layer, key}}
    end
    |> Enum.max(fn -> {0, {:unassigned, nil}} end)
    |> elem(1)
  end

  defp entries(paths) when is_list(paths), do: [{nil, paths}]
  defp entries(keyed), do: Enum.to_list(keyed)

  @doc "Whether the prefix `path` covers `file`."
  def covers?(path, file) do
    if String.ends_with?(path, "/"), do: String.starts_with?(file, path), else: file == path
  end

  @doc "Lines per layer over `files` under `root`, `:unassigned` included."
  def measure(root, files, layers) do
    zero = Map.new([:unassigned | Enum.map(layers, &elem(&1, 0))], &{&1, 0})

    Enum.reduce(files, zero, fn file, acc ->
      Map.update!(acc, layer(file, layers), &(&1 + lines(Path.join(root, file))))
    end)
  end

  defp lines(path), do: path |> File.read!() |> :binary.matches("\n") |> length()

  @doc """
  The kind of a reference from a file owned by `from` to a module owned by
  `to`, both `owner/2` results (`to` is `nil` for a module no file defines),
  or `nil`: `:sideways` between two keys of one keyed layer, `:private` to a
  module that is not `public?` of a layer `rules[:private]` guards from
  `from`'s, `:upward` to a layer `rules[:upward]` lists above `from`'s.
  """
  def kind(from, to, public?, rules)

  def kind({layer, a}, {layer, b}, _public?, _rules) when a != nil and b != nil and a != b,
    do: :sideways

  def kind({from, _}, {to, _}, public?, rules) do
    cond do
      !public? and to in Keyword.get(rules[:private] || [], from, []) -> :private
      to in Keyword.get(rules[:upward] || [], from, []) -> :upward
      true -> nil
    end
  end

  def kind(_from, _to, _public?, _rules), do: nil

  @doc """
  The kind of a reference between two files of one product when some of its
  packages are incubating (`incubating` maps a directory to its product key,
  `platform/FR-255`): `:incubating` from an incubating file to a module of the
  product outside its own directory, unless that module is public and in
  another incubating directory; `:private` from a product file outside every
  incubating directory to a module that is not `public?` inside one; else `nil`.
  """
  def incubating_kind(from_file, to_file, public?, incubating) do
    from = incubating_dir(from_file, incubating)
    to = incubating_dir(to_file, incubating)

    cond do
      from == to -> nil
      from != nil and (to == nil or not public?) -> :incubating
      from == nil and not public? -> :private
      true -> nil
    end
  end

  defp incubating_dir(file, incubating),
    do: Enum.find(Map.keys(incubating), &String.starts_with?(file, &1 <> "/"))

  @doc """
  What is wrong with each directory of `incubating` under `root`: not covered
  by its product's rows in `layers`, no `mix.exs`, or no `test` directory.
  """
  def incubating_problems(root, incubating, layers) do
    for {dir, key} <- Enum.sort(incubating),
        problem <- [
          owner(dir <> "/lib/x.ex", layers) != {:product, key} && "not covered by product #{key}",
          !File.regular?(Path.join([root, dir, "mix.exs"])) && "no mix.exs",
          !File.dir?(Path.join([root, dir, "test"])) && "no test directory"
        ],
        problem,
        do: {dir, problem}
  end
end
