defmodule Lagrange.Hosting.Recompute do
  @moduledoc """
  Starts a sandbox, and recovers one opened without the service port its stack
  now publishes.

  A Docker sandbox opened while `:sandbox_service_ports` was empty records
  `service_port: nil` and can never have an address, and `:provision` is an upsert
  that returns the old row untouched.

  When a start fails and the record carries no service port while its stack now
  publishes one, it rebuilds the **compute only**: destroys the old mechanism
  sandbox, opens a new one through `Lagrange.Hosting.Provision.provision_compute/3`
  with the stack's current port and image, writes both onto the same record, and
  starts once more. The repair ladder reaches the same rebuild through
  `rebuild_compute/1` for a mechanism reporting `:absent`.

  ⚠️ Compute only, never `Lagrange.Hosting.Destroy` plus a fresh provision, and once
  per call: a second failure is returned as it is. The record id, data store,
  workspace and addresses survive. `Lagrange.Hosting.AdvisoryLock` stops two
  callers taking it at once.
  """

  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.Provision
  alias Lagrange.Hosting.SandboxRecord

  require Logger

  @doc """
  `Lagrange.Hosting.Lifecycle.start_sandbox/2`, recovering a sandbox recorded without
  the port its stack now publishes.
  """
  @spec start_sandbox(struct(), keyword()) :: {:ok, struct()} | {:error, term()}
  def start_sandbox(record, opts \\ []) do
    case Lifecycle.start_sandbox(record, opts) do
      {:ok, _running} = ok ->
        ok

      {:error, reason} = error ->
        if stale?(record), do: recover(record, reason, opts), else: error
    end
  end

  @doc "Whether the record was opened without the port its stack publishes now."
  @spec stale?(struct()) :: boolean()
  def stale?(%{service_port: nil, mechanism: stack}) do
    Provision.service_port(%{target_stack: stack}) != nil
  end

  def stale?(_record), do: false

  @doc """
  Rebuilds a record's compute in place and returns the updated record, without
  starting it.

  The destroy is idempotent, so this is also the right call for compute that is
  already gone -- which is the case the repair ladder reaches it from.

  ⚠️ Compute only. See the moduledoc: the record id, database, workspace and
  addresses survive, and a caller that wants them gone wants
  `Lagrange.Hosting.Destroy` instead.
  """
  @spec rebuild_compute(struct()) :: {:ok, struct()} | {:error, term()}
  def rebuild_compute(record), do: rebuild(record)

  defp recover(record, reason, opts) do
    Logger.warning(
      "sandbox #{record.id}: start failed (#{inspect(reason)}) and it was opened " <>
        "without the port its stack now publishes; rebuilding its compute"
    )

    with {:ok, rebuilt} <- rebuild(record) do
      Lifecycle.start_sandbox(rebuilt, opts)
    end
  end

  defp rebuild(record) do
    environment = environment(record)

    with {:ok, mechanism} <- Lagrange.Hosting.Registry.fetch(record.mechanism),
         :ok <- release(mechanism, record),
         {:ok, compute} <-
           Provision.provision_compute(environment, record.id, record.data_store_ref) do
      record
      |> Ash.Changeset.for_update(
        :mark_provisioned,
        %{mechanism_ref: compute.sandbox.mechanism_ref},
        authorize?: false
      )
      |> Ash.Changeset.force_change_attribute(:service_port, compute.sandbox.service_port)
      |> Ash.Changeset.force_change_attribute(:template_ref, compute.sandbox.template_ref)
      |> Ash.update(authorize?: false)
      |> case do
        {:ok, _rebuilt} = ok ->
          ok

        {:error, error} ->
          _ = ExSandbox.destroy(mechanism, compute.sandbox)
          Lagrange.Hosting.Beam.Placements.release(mechanism, record.id, record.memory_limit_mb)
          {:error, {:recompute_not_recorded, error}}
      end
    end
  end

  defp release(mechanism, record) do
    case ExSandbox.destroy(mechanism, SandboxRecord.to_sandbox(record)) do
      {:error, reason} ->
        {:error, {:recompute_release_failed, reason}}

      _released ->
        Lagrange.Hosting.Beam.Placements.release(mechanism, record.id, record.memory_limit_mb)
    end
  end

  # The record's own facts stand in when the environment row is gone.
  defp environment(record) do
    from_record = %{
      id: record.environment_ref,
      owner_ref: record.owner_ref,
      target_stack: record.mechanism,
      template_name: record.template_ref,
      cpu_limit: record.cpu_limit,
      memory_limit_mb: record.memory_limit_mb,
      disk_quota_mb: record.disk_quota_mb
    }

    case environment_row(record.environment_ref) do
      {:ok, environment} ->
        environment
        |> Map.from_struct()
        |> Map.merge(Map.take(from_record, [:id, :owner_ref, :target_stack]))

      :error ->
        from_record
    end
  end

  defp environment_row(environment_ref) do
    case Ash.get(Lagrange.Hosting.Environment, environment_ref, authorize?: false) do
      {:ok, environment} -> {:ok, environment}
      {:error, _not_found} -> :error
    end
  end
end
