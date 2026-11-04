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
end
