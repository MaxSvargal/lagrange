defmodule Lagrange.Assets.UploadRefused do
  @moduledoc """
  Why a direct upload was not reserved or not stored (`assets/FR-016`). The
  reason is a field, the same terms `Lagrange.Storage.Content` and
  `Lagrange.Storage.Objects` refuse with, so a caller words it per reason;
  `Lagrange.Assets.upload_refusal/1` pulls it out of an Ash error.
  """
  @moduledoc tier: :internal
  use Splode.Error, fields: [:reason], class: :invalid

  @impl true
  def message(%{reason: {:object_too_large, limit}}),
    do: "the file is larger than the #{bytes(limit)} limit for one file"

  def message(%{reason: {:unsupported_content, :svg}}), do: "SVG files are not accepted"
  def message(%{reason: {:unsupported_content, :empty}}), do: "the file is empty"

  def message(%{reason: {:unsupported_content, _}}),
    do: "this kind of file is not accepted"

  def message(%{reason: {:upload_size_mismatch, declared, stored}}),
    do: "the stored file is #{stored} bytes, not the #{declared} that were declared"

  def message(%{reason: :upload_has_no_parts}), do: "no part of the file reached the store"

  def message(%{reason: reason}),
    do: "the store could not take the upload: #{inspect(reason)}"

  @doc "A byte count as a person reads it: `5 GB`, `25 MB`, `512 KB`."
  @spec bytes(non_neg_integer()) :: String.t()
  def bytes(n) when n >= 1_000_000_000, do: "#{rounded(n / 1_000_000_000)} GB"
  def bytes(n) when n >= 1_000_000, do: "#{rounded(n / 1_000_000)} MB"
  def bytes(n) when n >= 1_000, do: "#{rounded(n / 1_000)} KB"
  def bytes(n), do: "#{n} bytes"

  defp rounded(value) when value == trunc(value), do: trunc(value)
  defp rounded(value), do: Float.round(value, 1)
end
