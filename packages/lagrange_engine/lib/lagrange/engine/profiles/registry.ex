defmodule Lagrange.Engine.Profiles.Registry do
  @moduledoc """
  Rollback and retire, as publishes: a version is never changed, so
  rolling back publishes an old version's content again as the next version,
  naming it in `rolled_back_from` (`admin-console/FR-023/S2`), and retiring a
  layer publishes an empty, `retired` version.

  Each takes the caller's options (`actor:`), so the publish is authorized
  and audited as any other.
  """

  alias Lagrange.Engine.Profiles.Layer
  alias Lagrange.Engine.Models

  @doc "Publishes `old`'s content again as the next version, noting why."
  @spec rollback(Layer.t() | struct(), String.t(), keyword()) ::
          {:ok, struct()} | {:error, term()}
  def rollback(%Layer{} = old, note, opts) do
    old
    |> Map.take([:subject, :scope_kind, :scope_key, :settings, :retired])
    |> Map.merge(%{note: note, rolled_back_from: old.version})
    |> Lagrange.Engine.publish_profile_layer(opts)
  end

  def rollback(old, note, opts), do: Models.rollback(old, note, opts)

  @doc "Retires a layer: it stops applying, and its history stays."
  @spec retire(String.t(), atom(), String.t() | nil, String.t(), keyword()) ::
          {:ok, Layer.t()} | {:error, term()}
  def retire(subject, scope_kind, scope_key, note, opts) do
    Lagrange.Engine.publish_profile_layer(
      %{
        subject: subject,
        scope_kind: scope_kind,
        scope_key: scope_key,
        settings: %{},
        retired: true,
        note: note
      },
      opts
    )
  end
end
