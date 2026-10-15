defmodule Axonn.Engine.Key do
  @moduledoc """
  The one derivation of a stage's or an artifact's key (`agents/FR-404`): a
  digest over named components, kept beside them so two keys can say which
  components they differ in.
  """

  alias Axonn.Engine.Digest

  @compile {:no_warn_undefined, Decimal}

  @scheme 1
  @prefix "k#{@scheme}:"
  @run_particular ~w(run_id project_id thread_id artifacts)
  @handoff_particular ~w(stage_id attempt)

  @enforce_keys [:components, :digest]
  defstruct scheme: @scheme, components: %{}, digest: nil

  @type t :: %__MODULE__{
          scheme: pos_integer(),
          components: %{atom() => term()},
          digest: String.t()
        }

  @spec derive(map()) :: t()
  def derive(components) when is_map(components) do
    digest = Digest.canonical(%{"scheme" => @scheme, "components" => jsonable(components)})
    %__MODULE__{components: components, digest: @prefix <> digest}
  end

  @doc "The names of the components `left` and `right` differ in, sorted."
  @spec diff(t(), t()) :: [atom()]
  def diff(%__MODULE__{components: left}, %__MODULE__{components: right}) do
    (Map.keys(left) ++ Map.keys(right))
    |> Enum.uniq()
    |> Enum.reject(&(jsonable(Map.get(left, &1)) == jsonable(Map.get(right, &1))))
    |> Enum.sort()
  end

  @spec to_string(t() | String.t()) :: String.t()
  def to_string(%__MODULE__{digest: digest}), do: digest
  def to_string(digest) when is_binary(digest), do: digest

  @doc "A stage's key: `components` with its `:input` stripped of run-particular values."
  @spec stage(map()) :: t()
  def stage(components) when is_map(components) do
    components
    |> Map.update(:input, %{}, &canonical_input/1)
    |> derive()
  end

  @doc """
  An artifact's key: its stage's key and its type, and for a type that is
  never reused, its content digest too.
  """
  @spec artifact(t() | String.t(), atom(), :by_key | {:never, String.t()}) :: t()
  def artifact(stage_key, type, :by_key),
    do: derive(%{stage: __MODULE__.to_string(stage_key), type: type})

  def artifact(stage_key, type, {:never, content_digest}),
    do: derive(%{stage: __MODULE__.to_string(stage_key), type: type, content: content_digest})

  @doc "`input` without the values that name one run rather than what it asks."
  @spec canonical_input(map() | nil) :: map()
  def canonical_input(nil), do: %{}

  def canonical_input(input) when is_map(input) do
    input
    |> Enum.reject(fn {key, _value} -> particular?(key) end)
    |> Map.new(fn
      {key, value} when is_map(value) ->
        if Kernel.to_string(key) == "handoff",
          do: {key, value |> drop_handoff() |> canonical_input()},
          else: {key, timeless(value)}

      {key, value} ->
        {key, timeless(value)}
    end)
  end

  defp particular?(key) do
    key = Kernel.to_string(key)
    key in @run_particular or String.ends_with?(key, "_at")
  end

  defp drop_handoff(handoff),
    do: Map.reject(handoff, fn {key, _value} -> Kernel.to_string(key) in @handoff_particular end)

  defp timeless(map) when is_map(map) and not is_struct(map) do
    map
    |> Enum.reject(fn {key, _value} -> String.ends_with?(Kernel.to_string(key), "_at") end)
    |> Map.new(fn {key, value} -> {key, timeless(value)} end)
  end

  defp timeless(list) when is_list(list), do: Enum.map(list, &timeless/1)
  defp timeless(other), do: other

  defp jsonable(%__MODULE__{digest: digest}), do: digest
  defp jsonable(%{__struct__: Decimal} = decimal), do: Decimal.to_string(decimal)
  defp jsonable(%{__struct__: _} = struct), do: inspect(struct)
  defp jsonable(map) when is_map(map), do: Map.new(map, fn {k, v} -> {k, jsonable(v)} end)
  defp jsonable(list) when is_list(list), do: Enum.map(list, &jsonable/1)
  defp jsonable(tuple) when is_tuple(tuple), do: ["tuple" | jsonable(Tuple.to_list(tuple))]
  defp jsonable(atom) when is_atom(atom) and atom not in [nil, true, false], do: inspect(atom)
  defp jsonable(other), do: other
end
