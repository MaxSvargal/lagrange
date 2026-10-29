defmodule Lagrange.Hosting.TestPort do
  @moduledoc "A `Lagrange.Hosting.Product` for the package's tests."
  @behaviour Lagrange.Hosting.Product

  @impl true
  def workspace(tenant_id, environment_id),
    do: Lagrange.Storage.Filesystem.workspace_for(tenant_id, environment_id)

  @impl true
  def preview(_project, _opts), do: :absent

  @impl true
  def delete_project(_project, _opts), do: :ok

  @impl true
  def build_env(_environment), do: []

  @impl true
  def completion(_sandbox, _opts), do: :ok
end
