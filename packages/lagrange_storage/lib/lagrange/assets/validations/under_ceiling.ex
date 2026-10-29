defmodule Lagrange.Assets.Validations.UnderCeiling do
  @moduledoc """
  Refuses a declared size over the asset ceiling before anything is presigned,
  naming the ceiling (`assets/FR-015`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Assets.UploadRefused
  alias Lagrange.Storage.Objects

  @impl true
  def validate(changeset, _opts, _context) do
    size = Ash.Changeset.get_argument(changeset, :declared_size)

    case is_integer(size) and Objects.admit(:asset, size) do
      {:error, reason} -> {:error, UploadRefused.exception(reason: reason)}
      _fits -> :ok
    end
  end
end
