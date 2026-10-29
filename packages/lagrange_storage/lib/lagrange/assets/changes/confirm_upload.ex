defmodule Lagrange.Assets.Changes.ConfirmUpload do
  @moduledoc """
  Completes a direct upload and records what the store holds: size, media
  type from the leading bytes and a streamed checksum (`assets/FR-016`). A
  refused type deletes the object.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Assets.UploadRefused
  alias Lagrange.Storage.Content
  alias Lagrange.Storage.Objects

  @sniff_bytes 4096

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      asset = changeset.data

      case confirm(asset) do
        {:ok, stored} ->
          changeset
          |> Ash.Changeset.force_change_attributes(stored)
          |> Ash.Changeset.force_change_attributes(
            state: :stored,
            stored_at: DateTime.utc_now(),
            upload_id: nil
          )

        {:error, reason} ->
          Ash.Changeset.add_error(changeset, UploadRefused.exception(reason: reason))
      end
    end)
  end

  defp confirm(asset) do
    with :ok <- complete(asset),
         {:ok, %{byte_size: size}} <- Objects.head(asset.key),
         :ok <- same_size(size, asset.declared_size),
         {:ok, media_type} <- sniff(asset.key, size),
         {:ok, %{checksum: checksum}} <- Objects.digest(asset.key) do
      {:ok, %{byte_size: size, media_type: media_type, checksum: checksum}}
    else
      {:error, {:unsupported_content, _} = reason} ->
        Objects.delete(asset.key)
        {:error, reason}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp complete(%{upload_id: nil}), do: :ok

  defp complete(asset) do
    case Objects.list_parts(asset.key, asset.upload_id) do
      {:ok, []} ->
        {:error, :upload_has_no_parts}

      {:ok, parts} ->
        Objects.complete_multipart(
          asset.key,
          asset.upload_id,
          Enum.map(parts, &{&1.number, &1.etag})
        )

      {:error, :object_not_found} = missing ->
        if match?({:ok, _}, Objects.head(asset.key)), do: :ok, else: missing

      {:error, _} = error ->
        error
    end
  end

  defp same_size(size, size), do: :ok
  defp same_size(stored, declared), do: {:error, {:upload_size_mismatch, declared, stored}}

  defp sniff(key, size) do
    case size do
      0 ->
        Content.media_type("")

      _ ->
        with {:ok, %{body: head}} <- Objects.get_range(key, 0..(min(size, @sniff_bytes) - 1)) do
          head |> whole_characters(size) |> Content.media_type()
        end
    end
  end

  defp whole_characters(head, size) when size <= byte_size(head), do: head

  defp whole_characters(head, _size) do
    case String.chunk(head, :valid) |> Enum.reverse() do
      [tail | rest] when byte_size(tail) < 4 ->
        if String.valid?(tail), do: head, else: rest |> Enum.reverse() |> IO.iodata_to_binary()

      _ ->
        head
    end
  end
end
