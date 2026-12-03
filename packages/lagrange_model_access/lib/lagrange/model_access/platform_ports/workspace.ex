defmodule Lagrange.Platform.Ports.Workspace do
  @moduledoc """
  `Lagrange.Engine.Workspace` over `Lagrange.Storage` (`engine/FR-442`,
  `platform/FR-053`). The project is read from the engine's `resources:
  [project: ...]`; sandboxes, environments and network grants go to the
  product's `hooks: [hosting: module]`, an `Lagrange.Platform.Ports.Hosting`,
  else to `Lagrange.Hosting.PlatformPort` when hosting is registered, else to
  `Lagrange.Platform.Ports.Unhosted`.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]
  @behaviour Lagrange.Engine.Workspace

  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Workspace.Session

  @impl true
  defdelegate workspace_for(tenant_id, environment_id), to: Filesystem

  @impl true
  defdelegate ensure_workspace_for(tenant_id, environment_id), to: Filesystem

  @impl true
  defdelegate run_path(attribution), to: Filesystem

  @impl true
  defdelegate workspace_path(attribution), to: Filesystem

  @impl true
  defdelegate git(root, args, env), to: Repository

  @impl true
  defdelegate pinned(root), to: Repository

  @impl true
  defdelegate status(root), to: Repository

  @impl true
  defdelegate head(root), to: Repository

  @impl true
  defdelegate changed_since(root, from, to), to: Repository

  @impl true
  defdelegate person_paths(root), to: Repository

  @impl true
  defdelegate person_ranges(root, path), to: Repository

  @impl true
  defdelegate platform_author, to: Repository

  @impl true
  defdelegate read(path), to: Backend

  @impl true
  defdelegate write(path, bytes, opts), to: Backend

  @impl true
  defdelegate append(path, bytes), to: Backend

  @impl true
  defdelegate ls(path), to: Backend

  @impl true
  defdelegate mkdir_p(path), to: Backend

  @impl true
  defdelegate exists?(path), to: Backend

  @impl true
  defdelegate rm(path), to: Backend

  @impl true
  defdelegate rm_rf(path), to: Backend

  @impl true
  defdelegate run(path, argv, opts), to: Backend

  @impl true
  defdelegate fetch_commit(root, from, sha), to: Session

  @impl true
  defdelegate publish_ref(root, ref, sha), to: Session

  @impl true
  defdelegate checkpoint(root, author), to: Session

  @impl true
  defdelegate keep(root, ref, sha, subject, author), to: Session

  @impl true
  defdelegate restore(root, sha, subject, author), to: Session

  @impl true
  def project(id), do: Ash.get(Lagrange.Engine.Workspace.project(), id, authorize?: false)

  @impl true
  def create_project(tenant_id, name, opts), do: hosting().create_project(tenant_id, name, opts)

  @impl true
  def create_environment(attrs, opts), do: hosting().create_environment(attrs, opts)

  @impl true
  def list_environments(opts), do: hosting().list_environments(opts)

  @impl true
  def list_installations(project_id, opts), do: hosting().list_installations(project_id, opts)

  @impl true
  def decide_host(host, port), do: hosting().decide_host(host, port)

  @impl true
  def grant_network(attrs, opts), do: hosting().grant_network(attrs, opts)

  @impl true
  def record_host_request(attrs, opts), do: hosting().record_host_request(attrs, opts)

  @impl true
  def open_host_requests(project_id, opts), do: hosting().open_host_requests(project_id, opts)

  @impl true
  def execute_in_sandbox(record, command, opts),
    do: hosting().execute_in_sandbox(record, command, opts)

  @impl true
  def destroy_sandbox(ref), do: hosting().destroy_sandbox(ref)

  @impl true
  def reserve_holder(holder, attrs, opts), do: hosting().reserve_holder(holder, attrs, opts)

  @impl true
  def attach_holder(holder, attrs, opts), do: hosting().attach_holder(holder, attrs, opts)

  @impl true
  def record_holder_sandbox(holder, attrs, opts),
    do: hosting().record_holder_sandbox(holder, attrs, opts)

  @impl true
  def record_holder_start(holder, attrs, opts),
    do: hosting().record_holder_start(holder, attrs, opts)

  @impl true
  def record_holder_restore(holder, restore, opts),
    do: hosting().record_holder_restore(holder, restore, opts)

  @impl true
  def detach_holder(holder, opts), do: hosting().detach_holder(holder, opts)

  @impl true
  def holder_attachment(holder, opts), do: hosting().holder_attachment(holder, opts)

  @impl true
  def backfill_holders(rows, opts), do: hosting().backfill_holders(rows, opts)

  @impl true
  def restore_holder(holder, opts), do: hosting().restore_holder(holder, opts)

  @impl true
  def live_sandboxes(), do: hosting().live_sandboxes()

  @impl true
  def registries(), do: hosting().registries()

  @impl true
  def restart_preview(environment_id), do: hosting().restart_preview(environment_id)

  @impl true
  def migration_version(path), do: hosting().migration_version(path)

  defp hosting,
    do: Lagrange.Engine.Config.get(:hooks, [])[:hosting] || default_hosting()

  defp default_hosting do
    product = Lagrange.Config.get_env(:lagrange_kernel, :product)

    if Lagrange.Hosting.Extension in Lagrange.Platform.Application.contributors(product),
      do: Lagrange.Hosting.PlatformPort,
      else: Lagrange.Platform.Ports.Unhosted
  end
end
