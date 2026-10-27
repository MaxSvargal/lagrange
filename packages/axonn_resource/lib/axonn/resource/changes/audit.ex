defmodule Axonn.Resource.Changes.Audit do
  @moduledoc """
  Runs the `audit_change` of `config :axonn_resource, :operator_access`
  (`platform/FR-004`, `engine/FR-442`).
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, opts, context), do: audit().change(changeset, opts, context)

  @impl true
  def atomic(changeset, opts, context), do: audit().atomic(changeset, opts, context)

  defp audit, do: Axonn.Resource.operator_access(:audit_change)
end
