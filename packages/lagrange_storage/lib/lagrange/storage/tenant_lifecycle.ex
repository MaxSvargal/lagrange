defmodule Lagrange.Storage.TenantLifecycle do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [Lagrange.Storage.Filesystem, Lagrange.Storage.Objects]

  @moduledoc """
  Storage's part of a tenant's lifecycle (`platform/FR-013`): a purged
  tenant's stored objects, then its workspace, are removed
  (`tenancy/FR-015`); its export copies its objects and keeps its archive
  under `exports/` (`tenancy/FR-031`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Tenancy.Lifecycle

  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Objects

  @archive_bytes 1024 * 1024 * 1024 * 1024
  @chunk 1024 * 1024

  @impl true
  def purge(tenant_id) do
    with :ok <- Objects.delete_prefix(tenant_id), do: Filesystem.remove_tenant(tenant_id)
  end

  @impl true
  def export_objects(tenant_id), do: Objects.list_keys(tenant_id)

  @impl true
  def export_object(key, path), do: copy(key, path)

  @impl true
  def put_export(tenant_id, export_id, name, path) do
    with {:ok, key} <- Objects.export_key(tenant_id, export_id, name) do
      Objects.put_stream(key, File.stream!(path, @chunk), content_type(name),
        max_bytes: @archive_bytes
      )
    end
  end

  @impl true
  def get_export(tenant_id, export_id, name, path) do
    with {:ok, key} <- Objects.export_key(tenant_id, export_id, name), do: copy(key, path)
  end

  @impl true
  def export_url(tenant_id, export_id, name) do
    with {:ok, key} <- Objects.export_key(tenant_id, export_id, name),
         do: Objects.presign_get(key, expires: 300)
  end

  @impl true
  def delete_export(tenant_id, export_id), do: Objects.delete_export(tenant_id, export_id)

  defp copy(key, path) do
    case Objects.stream_to(key, File.stream!(path)) do
      {:ok, _} ->
        :ok

      {:error, :object_not_found} ->
        File.rm(path)
        :missing

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp content_type(name) do
    if String.ends_with?(name, ".zip"), do: "application/zip", else: "application/x-ndjson"
  end
end
