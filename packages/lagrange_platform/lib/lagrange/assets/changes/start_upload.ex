defmodule Lagrange.Assets.Changes.StartUpload do
  @moduledoc """
  Starts the multipart upload under the asset's derived key and records its
  upload id (`assets/FR-016`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Assets.UploadRefused
  alias Lagrange.Storage.Objects

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      key = Ash.Changeset.get_attribute(changeset, :key)

      case Objects.create_multipart(key, "application/octet-stream") do
        {:ok, upload_id} ->
          Ash.Changeset.force_change_attribute(changeset, :upload_id, upload_id)

        {:error, reason} ->
          Ash.Changeset.add_error(changeset, UploadRefused.exception(reason: reason))
      end
    end)
  end
end
