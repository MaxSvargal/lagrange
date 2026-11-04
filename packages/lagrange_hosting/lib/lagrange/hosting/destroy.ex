defmodule Lagrange.Hosting.Destroy do
  @moduledoc """
  Reclaims a sandbox, retry-safely.

  Not a saga: destroy has nothing to roll back to, it already is the
  rollback. Every step runs even after an earlier one fails, and the
  failures are collected and reported together, so a partial failure leaves
  the caller able to call again and finish what the first call did not.

  Every step treats an already-absent resource as success. A destroy that
  failed halfway leaves some resources gone and some present; if the gone
  ones errored on retry, the retry could never succeed.

  Order: mechanism, then storage, then routing, then the registry row.
  Compute is released first because it may still be using the database;
  dropping storage out from under a running sandbox produces connection
  errors that look like faults rather than a destroy. The registry row goes
  last and only when every other step succeeded (see `remove_record/2`) —
  while the row exists, reconciliation can still find and finish the job.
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
        # No registry row: an already-removed sandbox still destroys
        # successfully. The data store is still swept, because the row can be
        # gone while the database it named is not.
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
      # Derived and custom domains alike: releasing only derived addresses
      # would leave a tenant's own domain pointing at a gone environment, and
      # then at whatever next takes the hostname.
      #
      # Inside `collect/3` rather than before it: a routing release that fails
      # must not strand the compute teardown, and is reported as a partial
      # destroy rather than swallowed, because a hostname still routing to a
      # destroyed sandbox is exactly what an operator needs to know about.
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

  # Runs the step regardless of what came before, and keeps the failure rather
  # than raising on it. A raise here would strand the steps after this one.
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

  # `environment_ref` is a string on the registry row; the routing resource keys
  # on the environment's uuid. Nothing to release when it is absent.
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
        # The mechanism that built this sandbox is not registered, so its
        # compute cannot be released from here. Reported rather than swallowed:
        # something is still running, and the honest outcome is a partial
        # destroy the operator can act on.
        error
    end
  end

  # ⚠️ The row survives a partial destroy. `collect/3` runs every step
  # regardless, so without this guard an unreachable mechanism would still
  # lose its row, orphaning its compute.
  #
  # It also keeps the failure retryable: `destroy_sandbox/2` given an id with
  # no row cannot reach a mechanism, which is named on the row.
  defp remove_record(_record, [_ | _] = failures) do
    {:error, {:kept_for_retry, Keyword.keys(failures)}}
  end

  defp remove_record(record, []) do
    # The credential row cascades on this delete (`on_delete: :delete_all`),
    # so there is no separate credential step; deleting the rows
    # independently would race.
    case Ash.destroy(record, authorize?: false) do
      :ok -> :ok
      {:ok, _} -> :ok
      {:error, error} -> if Provision.already_gone?(error), do: :ok, else: {:error, error}
    end
  end

  defp write_operation_record(record, result, duration_ms, opts) do
    # Written after the registry row is deleted, which is why
    # `Lagrange.Hosting.OperationRecord` stores attribution as plain refs rather
    # than as relationships — a traversal-based record would have nothing
    # left to traverse at this point.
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
