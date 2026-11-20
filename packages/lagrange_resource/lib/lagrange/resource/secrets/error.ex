defmodule Lagrange.Resource.Secrets.Error do
  @moduledoc """
  A declared secret that could not be opened (`platform/FR-279`). It names the
  resource and the attribute, never the value.

  `reason` is `:unreadable` when the value fails authentication under every
  key the release holds (tampered with, or written under another key), and
  `:malformed` when it is not a sealed value at all.
  """

  defexception [:resource, :field, :reason]

  @type t :: %__MODULE__{
          resource: String.t(),
          field: String.t(),
          reason: :unreadable | :malformed
        }

  @impl true
  def message(%__MODULE__{resource: resource, field: field, reason: :unreadable}),
    do:
      "the secret #{field} of #{resource} could not be read: it was changed after it was " <>
        "written, or written under a key this release does not hold"

  def message(%__MODULE__{resource: resource, field: field, reason: :malformed}),
    do: "the secret #{field} of #{resource} is not a sealed value"

  @doc false
  @spec for_aad(String.t(), :unreadable | :malformed) :: t()
  def for_aad(aad, reason) do
    {resource, field} =
      case String.split(aad, ".") |> Enum.reverse() do
        [field | resource] when resource != [] ->
          {resource |> Enum.reverse() |> Enum.join("."), field}

        _ ->
          {"an undeclared resource", aad}
      end

    %__MODULE__{resource: resource, field: field, reason: reason}
  end
end
