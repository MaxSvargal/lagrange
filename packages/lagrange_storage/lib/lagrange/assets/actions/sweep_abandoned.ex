defmodule Lagrange.Assets.Actions.SweepAbandoned do
  @moduledoc """
  Discards reserved assets whose upload was never confirmed, with their
  objects (`assets/FR-017`): the multipart upload is aborted and the object
  deleted before the row, as `assets/FR-006` orders a removal. An asset whose
  object the store refused to remove keeps its row for the next sweep.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  require Logger

  alias Lagrange.Storage.Objects

  @impl true
  def run(input, _opts, _context) do
    input.resource
    |> Ash.Query.for_read(:abandoned, %{}, authorize?: false)
    |> Ash.read!(authorize?: false)
    |> Enum.each(&discard/1)

    :ok
  end

  defp discard(asset) do
    with :ok <- abort(asset),
         :ok <- Objects.delete(asset.key),
         :ok <- delete_poster(asset),
         :ok <- Ash.destroy(asset, action: :discard, authorize?: false, tenant: asset.tenant_id) do
      :ok
    else
      {:error, reason} ->
        Logger.warning("abandoned asset #{asset.id} not discarded: #{inspect(reason)}")
    end
  end

  defp abort(%{upload_id: nil}), do: :ok
  defp abort(%{key: key, upload_id: upload_id}), do: Objects.abort_multipart(key, upload_id)

  defp delete_poster(%{poster_key: key}) when is_binary(key), do: Objects.delete(key)
  defp delete_poster(_asset), do: :ok
end
