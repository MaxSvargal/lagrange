defmodule Lagrange.Hosting.RestoreGaps do
  @moduledoc """
  What a restore left dangling, per tenant, changing nothing
  (`back-up-and-restore-the-platform` D8, FR-041).

  Each source is restored to its own newest point, so the database can name
  an asset, a workspace commit or a sandbox database the other sources never
  recovered. This lists them, and the tenants the operator offboarded after
  the restore target, which the restored database still holds active.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Hosting.Artifact
  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Objects
  alias Lagrange.Storage.Repository

  @type gaps :: %{
          assets: [String.t()],
          workspaces: [String.t()],
          commits: [{String.t(), String.t()}],
          sandboxes: [String.t()]
        }

  @type report :: %{tenants: %{String.t() => gaps()}, offboarded: [String.t()]}

  @doc """
  The report. `opts` replace a source: `:assets` (`[%{id, tenant_id}]`),
  `:object?` (`(%{id, tenant_id}) -> boolean`), `:artifacts`
  (`[%{tenant_id, environment_id, sha}]`), `:workspace`
  (`(tenant_id, environment_id) -> Path.t() | nil`), `:commit?`
  (`(Path.t(), sha) -> boolean`), `:sandboxes` (`[%{id, tenant_id}]`),
  `:inventory` (`%{databases, roles}`), `:active_tenants` and `:offboarded`
  (tenant ids).
  """
  @spec run(keyword()) :: {:ok, report()} | {:error, term()}
  def run(opts \\ []) do
    with {:ok, inventory} <- inventory(opts) do
      object? = Keyword.get(opts, :object?, &object?/1)
      workspace = Keyword.get(opts, :workspace, &workspace/2)
      commit? = Keyword.get(opts, :commit?, &commit?/2)
      active = Keyword.get_lazy(opts, :active_tenants, &active_tenants/0)
      offboarded = Keyword.get(opts, :offboarded, [])

      opts =
        opts
        |> Keyword.put_new_lazy(:assets, fn -> per_tenant(active, &stored_assets/1) end)
        |> Keyword.put_new_lazy(:artifacts, fn -> per_tenant(active, &artifact_rows/1) end)
        |> Keyword.put_new_lazy(:sandboxes, fn -> per_tenant(active, &sandbox_records/1) end)

      tenants =
        [
          {:assets, assets(opts, object?)},
          {:workspaces, workspaces(opts, workspace)},
          {:commits, commits(opts, workspace, commit?)},
          {:sandboxes, sandboxes(opts, inventory)}
        ]
        |> Enum.reduce(%{}, &merge/2)

      {:ok, %{tenants: tenants, offboarded: Enum.filter(offboarded, &(&1 in active))}}
    end
  end

  @doc "The report as lines, one per gap, naming the tenant."
  @spec lines(report()) :: [String.t()]
  def lines(%{tenants: tenants, offboarded: offboarded}) do
    gap_lines =
      for {tenant, gaps} <- Enum.sort(tenants),
          {kind, entries} <- Enum.sort(gaps),
          entry <- entries,
          do: "tenant #{tenant}: #{kind} #{format(entry)}"

    gap_lines ++ Enum.map(offboarded, &"tenant #{&1}: offboarded after the restore target")
  end

  defp format({environment, sha}), do: "#{environment}@#{sha}"
  defp format(entry), do: entry

  defp merge({kind, pairs}, tenants) do
    pairs
    |> Enum.uniq()
    |> Enum.reduce(tenants, fn {tenant, entry}, acc ->
      acc
      |> Map.put_new(tenant, %{assets: [], workspaces: [], commits: [], sandboxes: []})
      |> update_in([tenant, kind], &[entry | &1])
    end)
  end

  defp assets(opts, object?) do
    opts
    |> Keyword.fetch!(:assets)
    |> Enum.reject(object?)
    |> Enum.map(&{&1.tenant_id, &1.id})
  end

  defp workspaces(opts, workspace) do
    for artifact <- artifacts(opts),
        path = workspace.(artifact.tenant_id, artifact.environment_id),
        not workspace?(path),
        do: {artifact.tenant_id, artifact.environment_id}
  end

  defp commits(opts, workspace, commit?) do
    for artifact <- artifacts(opts),
        path = workspace.(artifact.tenant_id, artifact.environment_id),
        workspace?(path),
        not commit?.(path, artifact.sha),
        do: {artifact.tenant_id, {artifact.environment_id, artifact.sha}}
  end

  defp sandboxes(opts, inventory) do
    for sandbox <- Keyword.fetch!(opts, :sandboxes),
        identifier = DataStore.identifier(sandbox.id),
        identifier not in inventory.databases or identifier not in inventory.roles,
        do: {sandbox.tenant_id, sandbox.id}
  end

  defp artifacts(opts), do: Keyword.fetch!(opts, :artifacts)

  defp workspace?(nil), do: false
  defp workspace?(path), do: Lagrange.Storage.Backend.dir?(Path.join(path, ".git"))

  defp inventory(opts) do
    case Keyword.fetch(opts, :inventory) do
      {:ok, inventory} -> {:ok, inventory}
      :error -> DataStore.inventory()
    end
  end

  defp object?(%{id: id, tenant_id: tenant_id}) do
    with {:ok, key} <- Objects.key(%{tenant_id: tenant_id, id: id}),
         {:ok, _} <- Objects.head(key) do
      true
    else
      _ -> false
    end
  end

  defp workspace(tenant_id, environment_id) do
    case Filesystem.workspace_for(tenant_id, environment_id) do
      {:ok, path} -> path
      _ -> nil
    end
  end

  defp commit?(path, sha), do: Repository.present(path, sha) == :ok

  defp per_tenant(tenants, read), do: Enum.flat_map(tenants, read)

  defp stored_assets(tenant) do
    Lagrange.Assets.Asset
    |> Ash.Query.filter(state == :stored)
    |> Ash.read!(tenant: tenant, authorize?: false)
    |> Enum.map(&%{id: &1.id, tenant_id: &1.tenant_id})
  end

  defp artifact_rows(tenant) do
    Artifact
    |> Ash.read!(tenant: tenant, authorize?: false)
    |> Enum.map(
      &%{
        tenant_id: &1.owner_ref,
        environment_id: &1.source_environment_ref,
        sha: &1.source_commit_sha
      }
    )
  end

  defp sandbox_records(tenant) do
    SandboxRecord
    |> Ash.read!(tenant: tenant, authorize?: false)
    |> Enum.map(&%{id: &1.id, tenant_id: &1.owner_ref})
  end

  defp active_tenants do
    {:ok, tenants} = Lagrange.Tenancy.list_active_tenants(authorize?: false)
    Enum.map(tenants, & &1.id)
  end
end
