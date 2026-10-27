defmodule Lagrange.ModelAccess.ProviderInputs do
  @moduledoc """
  The URLs a media provider fetches a step's declared inputs by
  (`assets/FR-005`): one presigned GET per declared input, issued when the
  step calls the provider, after the scope is checked, and valid for 15
  minutes. Never shown to a person or an agent.
  """
  @moduledoc tier: :internal
  alias Lagrange.Assets
  alias Lagrange.Storage.Objects.ProviderGet

  @ttl_seconds 15 * 60

  @type url :: %{asset_id: Ash.UUID.t(), url: String.t()}

  @doc """
  One URL per asset in `inputs`, the step's declared inputs, in their order;
  `{:error, {:input_not_readable, ids}}` when the scope cannot read every one
  of them as a stored asset. Options: `:scope` (required), `:now`.
  """
  @spec urls([Ash.UUID.t()], keyword()) ::
          {:ok, [url()]} | {:error, {:input_not_readable, [Ash.UUID.t()]} | term()}
  def urls(inputs, opts) when is_list(inputs) do
    inputs = Enum.uniq(inputs)

    with {:ok, assets} <- readable(inputs, Keyword.fetch!(opts, :scope)),
         [] <- inputs -- Enum.map(assets, & &1.id) do
      by_id = Map.new(assets, &{&1.id, &1})
      sign(inputs, by_id, Keyword.take(opts, [:now]))
    else
      missing when is_list(missing) -> {:error, {:input_not_readable, missing}}
      {:error, _} = error -> error
    end
  end

  defp readable([], _scope), do: {:ok, []}

  defp readable(ids, scope) do
    Assets.list_assets(scope: scope, query: [filter: [id: [in: ids], state: :stored]])
  end

  defp sign(inputs, by_id, opts) do
    Enum.reduce_while(inputs, {:ok, []}, fn id, {:ok, urls} ->
      case ProviderGet.presign_get(Map.fetch!(by_id, id).key, @ttl_seconds, opts) do
        {:ok, url} -> {:cont, {:ok, [%{asset_id: id, url: url} | urls]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, urls} -> {:ok, Enum.reverse(urls)}
      error -> error
    end
  end
end
