defmodule Lagrange.Hosting.PlatformPort do
  @moduledoc """
  The `Lagrange.Platform.Ports.Hosting` over `Lagrange.Hosting`, the default when hosting is registered
  and the product configures no port (`platform/FR-231`).
  """
  @moduledoc tier: :public

  @behaviour Lagrange.Platform.Ports.Hosting

  require Ash.Query

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Attachments

  @impl true
  defdelegate create_project(tenant_id, name, opts), to: Hosting

  @impl true
  defdelegate create_environment(attrs, opts), to: Hosting

  @impl true
  defdelegate list_environments(opts), to: Hosting

  @impl true
  defdelegate list_installations(project_id, opts), to: Hosting

  @impl true
  defdelegate decide_host(host, port), to: Hosting.KnownHosts, as: :decide

  @impl true
  defdelegate grant_network(attrs, opts), to: Hosting

  @impl true
  defdelegate record_host_request(attrs, opts), to: Hosting

  @impl true
  defdelegate open_host_requests(project_id, opts), to: Hosting

  @impl true
  defdelegate execute_in_sandbox(record, command, opts), to: Hosting.Interface

  @impl true
  defdelegate destroy_sandbox(ref), to: Hosting.Destroy

  @impl true
  def reserve_holder(holder, attrs, opts),
    do: Attachments.reserve(holder, attrs, hosting_opts(opts))

  @impl true
  def attach_holder(holder, attrs, opts),
    do: Attachments.attach(holder, attrs, hosting_opts(opts))

  @impl true
  def record_holder_sandbox(holder, attrs, opts) do
    opts = hosting_opts(opts)

    case Attachments.attachment(holder, opts) do
      {:ok, nil} -> Attachments.reserve(holder, attrs, opts)
      {:ok, _attachment} -> Attachments.record_sandbox(holder, attrs, opts)
      error -> error
    end
  end

  @impl true
  def record_holder_start(holder, attrs, opts),
    do: when_attached(holder, opts, &Attachments.record_start(holder, attrs, &1))

  @impl true
  def record_holder_restore(holder, restore, opts),
    do: when_attached(holder, opts, &Attachments.record_restore(holder, restore, &1))

  @impl true
  def detach_holder(holder, opts), do: Attachments.detach(holder, hosting_opts(opts))

  @impl true
  def holder_attachment(holder, opts), do: Attachments.attachment(holder, hosting_opts(opts))

  @impl true
  def backfill_holders(rows, opts), do: Attachments.backfill(rows, opts)

  @impl true
  def restore_holder(holder, opts), do: Hosting.Restore.restore(holder, hosting_opts(opts))

  defp when_attached(holder, opts, record) do
    opts = hosting_opts(opts)

    case Attachments.attachment(holder, opts) do
      {:ok, nil} -> {:ok, nil}
      {:ok, _attachment} -> record.(opts)
      error -> error
    end
  end

  defp hosting_opts(opts) do
    case Keyword.pop(opts, :tenant_id) do
      {nil, opts} -> opts
      {tenant_id, opts} -> Keyword.put(opts, :actor, Hosting.Actor.for_tenant_id(tenant_id))
    end
  end

  @impl true
  def live_sandboxes do
    Hosting.SandboxRecord
    |> Ash.Query.filter(state in [:starting, :running])
    |> Ash.Query.sort(state_changed_at: :desc)
    |> Ash.read!(authorize?: false)
    |> Enum.map(
      &%{
        id: &1.id,
        environment_ref: &1.environment_ref,
        state: &1.state,
        mechanism: &1.mechanism,
        since: &1.state_changed_at,
        last_request_at: &1.last_request_at
      }
    )
  end

  @impl true
  def registries, do: [{Lagrange.Hosting.StatusWatcher.Registry, :sandbox_watcher}]

  @impl true
  def restart_preview(environment_id) do
    with {:ok, record} <- Hosting.sandbox_for_environment(environment_id),
         do: Hosting.MaterializedApp.restart(record)
  end

  @impl true
  defdelegate migration_version(path),
    to: Lagrange.Platform.MigrationClassifier,
    as: :version_from_path
end
