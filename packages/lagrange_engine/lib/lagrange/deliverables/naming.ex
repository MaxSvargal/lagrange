defmodule Lagrange.Deliverables.Naming do
  @moduledoc """
  A deliverable's file name (`agents/FR-489`): the pattern filled from the
  run's inputs, the map item's `index` and `key`, and the `variant`, cut
  to 120 bytes before the extension and made unique within the run by a
  numeric suffix. No path separator or control character survives.
  """
  @moduledoc tier: :extension

  @max_stem 120
  @builtins ~w(index key variant)

  @doc "Placeholders a pattern may use besides the start form's and the map keys."
  @spec builtins() :: [String.t()]
  def builtins, do: @builtins

  @doc "The placeholder names a pattern contains."
  @spec placeholders(String.t()) :: [String.t()]
  def placeholders(pattern) do
    ~r/\{([^{}]+)\}/ |> Regex.scan(pattern, capture: :all_but_first) |> List.flatten()
  end

  @doc "`pattern` filled from `values` (string keys), then cleaned and cut, plus `.ext`."
  @spec name(String.t(), %{optional(String.t()) => term()}, String.t()) :: String.t()
  def name(pattern, values, ext) do
    stem =
      Regex.replace(~r/\{([^{}]+)\}/, pattern, fn _all, key ->
        values |> Map.get(key, "") |> to_string()
      end)

    stem |> clean() |> cut(@max_stem) |> Kernel.<>(ext_part(ext))
  end

  @doc """
  Gives each `{id, name}` its unique file name against `taken`, a list of
  names already recorded for the run. The second `a.mp4` becomes `a-2.mp4`.
  """
  @spec unique([{term(), String.t()}], [String.t()]) :: [{term(), String.t()}]
  def unique(named, taken \\ []) do
    {result, _seen} =
      Enum.map_reduce(named, MapSet.new(taken), fn {id, name}, seen ->
        free = Enum.find(candidates(name), &(not MapSet.member?(seen, &1)))
        {{id, free}, MapSet.put(seen, free)}
      end)

    result
  end

  defp candidates(name) do
    ext = Path.extname(name)
    stem = Path.rootname(name, ext)
    Stream.concat([name], Stream.map(Stream.iterate(2, &(&1 + 1)), &"#{stem}-#{&1}#{ext}"))
  end

  defp clean(stem) do
    stem
    |> String.replace(~r/[\/\\[:cntrl:]]/u, "")
    |> String.trim()
    |> case do
      "" -> "file"
      "." <> rest -> "file" <> rest
      cleaned -> cleaned
    end
  end

  defp cut(stem, max) when byte_size(stem) <= max, do: stem

  defp cut(stem, max) do
    stem |> binary_part(0, max) |> trim_partial()
  end

  defp trim_partial(binary) do
    if String.valid?(binary),
      do: binary,
      else: binary |> binary_part(0, byte_size(binary) - 1) |> trim_partial()
  end

  defp ext_part(""), do: ""
  defp ext_part("." <> _ = ext), do: ext
  defp ext_part(ext), do: "." <> ext
end
