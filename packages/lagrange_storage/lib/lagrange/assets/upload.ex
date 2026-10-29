defmodule Lagrange.Assets.Upload do
  @moduledoc """
  An input whose value is a stored asset id, or a list of them with
  `many?: true` (`agents/FR-483`). `checked/3` reads each asset in the
  caller's scope and refuses one that is missing or another tenant's (one
  message for both), not yet stored, of a media type `accept` does not
  name, or over `max_bytes`.
  """
  @moduledoc tier: :internal
  use Ash.Type

  alias Lagrange.Assets

  @impl true
  def constraints do
    [
      accept: [
        type: {:list, :string},
        default: [],
        doc: "Media types, `video/*` naming a family."
      ],
      max_bytes: [type: :pos_integer, doc: "The size ceiling of each file."],
      many?: [type: :boolean, default: false, doc: "Whether it takes several files."]
    ]
  end

  @impl true
  def storage_type(constraints), do: if(constraints[:many?], do: {:array, :uuid}, else: :uuid)

  @impl true
  def cast_input(nil, _constraints), do: {:ok, nil}

  def cast_input(value, constraints) do
    if constraints[:many?], do: ids(List.wrap(value)), else: id(value)
  end

  @impl true
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(value, _constraints), do: {:ok, value}

  @doc "The value when every asset it names may be used in `scope`, else why each may not."
  @spec checked(String.t() | [String.t()] | nil, keyword(), term()) ::
          {:ok, term()} | {:error, String.t()}
  def checked(nil, _constraints, _scope), do: {:ok, nil}

  def checked(value, constraints, scope) do
    case value |> List.wrap() |> Enum.flat_map(&refusal(&1, constraints, scope)) do
      [] -> {:ok, value}
      refusals -> {:error, Enum.join(refusals, "; ")}
    end
  end

  defp refusal(id, constraints, scope) do
    case scope && Assets.get_asset(id, scope: scope) do
      {:ok, asset} -> List.wrap(of(asset, constraints))
      _missing_or_foreign -> ["one of the chosen files is no longer available; choose it again"]
    end
  end

  defp of(asset, constraints) do
    max = constraints[:max_bytes]

    cond do
      asset.state != :stored ->
        "#{asset.filename} is not uploaded yet"

      not accepted?(asset.media_type, Keyword.get(constraints, :accept, [])) ->
        "#{asset.filename} is #{asset.media_type}, which is not accepted"

      max != nil and (asset.byte_size || 0) > max ->
        "#{asset.filename} is over #{max} bytes"

      true ->
        nil
    end
  end

  defp accepted?(_media_type, []), do: true

  defp accepted?(media_type, accept) do
    Enum.any?(accept, fn pattern ->
      case String.split(pattern, "/*") do
        [family, ""] -> String.starts_with?(media_type, family <> "/")
        _exact -> media_type == pattern
      end
    end)
  end

  defp ids(values) do
    Enum.reduce_while(values, {:ok, []}, fn value, {:ok, ids} ->
      case id(value) do
        {:ok, id} -> {:cont, {:ok, ids ++ [id]}}
        :error -> {:halt, :error}
      end
    end)
  end

  defp id(value) do
    case Ash.Type.cast_input(:uuid, value, []) do
      {:ok, id} when is_binary(id) -> {:ok, id}
      _invalid -> :error
    end
  end
end
