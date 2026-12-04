defmodule Lagrange.Hosting.Destroy do
  @moduledoc """
  Reclaims a sandbox, retry-safely.

  Every step runs even after an earlier one fails and treats an already-absent
  resource as success; the failures are reported together, so a caller can call
  again.

  Order: mechanism, then storage, then routing, then the registry row, which goes
  only when every other step succeeded (`remove_record/2`).
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.Provision

  @doc """
  Destroys a sandbox and everything provisioned for it.

  Returns `:ok` when every resource is gone — including when it was already
  gone. Returns `{:error, {:partial_destroy, failures}}` when something could
  not be released, and the call is safe to retry.
  """
  @spec destroy_sandbox(struct() | String.t(), keyword()) :: :ok | {:error, term()}
  def destroy_sandbox(sandbox, opts \\ [])

  def destroy_sandbox(sandbox_id, opts) when is_binary(sandbox_id) do
    case Ash.get(Lagrange.Hosting.SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, record} ->
        destroy_sandbox(record, opts)

      {:error, error} ->
        if Provision.already_gone?(error) do
          case DataStore.destroy(sandbox_id) do
            :ok -> :ok
            {:error, reason} -> {:error, {:partial_destroy, [data_store: reason]}}
          end
        else
          {:error, error}
        end
    end
  end

  def destroy_sandbox(record, opts) when is_struct(record) do
    started_at = System.monotonic_time(:millisecond)

    failures =
      []
      |> collect(:mechanism, fn -> release_compute(record) end)
      |> collect(:data_store, fn ->
        DataStore.destroy(record.id, %{
          owner_ref: record.owner_ref,
          environment_ref: record.environment_ref
        })
      end)
      |> collect(:domains, fn -> release_domains(record) end)
      # ⚠️ **Conditional, and last.** See `remove_record/2`.
      |> then(fn failures ->
        collect(failures, :registry, fn -> remove_record(record, failures) end)
      end)
      |> Enum.reverse()

    result = if failures == [], do: :ok, else: {:error, {:partial_destroy, failures}}

    write_operation_record(
      record,
      result,
      System.monotonic_time(:millisecond) - started_at,
      opts
    )

    result
  end

  defp collect(failures, key, fun) do
    case fun.() do
      :ok ->
        failures

      {:ok, _} ->
        failures

      {:error, reason} ->
        Logger.warning("destroy step #{key} failed: #{inspect(reason)}")
        [{key, reason} | failures]
    end
  rescue
    exception -> [{key, exception} | failures]
  end

  defp release_domains(%{environment_ref: nil}), do: :ok

  defp release_domains(%{environment_ref: environment_ref}) do
    case Lagrange.Hosting.Routing.release_environment_domains(environment_ref) do
      {:ok, _count} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp release_compute(%{mechanism: nil}), do: :ok

  defp release_compute(record) do
    case Lagrange.Hosting.Registry.fetch(record.mechanism) do
      {:ok, mechanism} ->
        with :ok <-
               ExSandbox.destroy(mechanism, Lagrange.Hosting.SandboxRecord.to_sandbox(record)) do
          Lagrange.Hosting.Beam.Placements.release(mechanism, record.id, record.memory_limit_mb)
        end

      {:error, {:unknown_stack, _}} = error ->
        error
    end
  end

  # ⚠️ The row survives a partial destroy. `collect/3` runs every step
  # regardless, so without this guard an unreachable mechanism would still
  # lose its row, orphaning its compute.
  defp remove_record(_record, [_ | _] = failures) do
    {:error, {:kept_for_retry, Keyword.keys(failures)}}
  end

  defp remove_record(record, []) do
    case Ash.destroy(record, authorize?: false) do
      :ok -> :ok
      {:ok, _} -> :ok
      {:error, error} -> if Provision.already_gone?(error), do: :ok, else: {:error, error}
    end
  end

  defp write_operation_record(record, result, duration_ms, opts) do
    OperationLog.record(
      :destroy,
      %{
        owner_ref: record.owner_ref,
        project_ref: Keyword.get(opts, :project_ref),
        environment_ref: record.environment_ref,
        sandbox_ref: record.id,
        duration_ms: duration_ms,
        occurred_at: DateTime.utc_now()
      },
      result,
      &Provision.classify/1
    )
  end
end
