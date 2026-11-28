defmodule Lagrange.Hosting.Reconcile do
  @moduledoc """
  Makes recorded state agree with what the mechanism actually runs.

  | Direction | What is done |
  |---|---|
  | Recorded running, mechanism says absent | The record is marked failed |
  | Mechanism running, nothing recorded | The sandbox is terminated and the termination recorded |

  An unrecorded sandbox is never adopted: the mechanism returns an opaque ref, and
  inventing an owner would attribute someone's compute to the wrong tenant.

  A backstop for a host that died mid-provision, where no compensation runs. The
  schedule is the host's to configure; this module reconciles once per invocation.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :hosting_reconcile, max_attempts: 3

  require Ash.Query
  require Logger

  @doc """
  Reconciles every registered mechanism.

  Returns counts: `reconciled` is records moved to `failed` because the
  mechanism no longer has them; `orphans` is unrecorded sandboxes terminated.
  Then, even when a mechanism raised, releases the placements whose holder is
  gone and recounts each gateway (`sandbox/FR-307`, `sandbox/FR-309`).
  """
  @spec reconcile_sandboxes(keyword()) ::
          {:ok, %{reconciled: non_neg_integer(), orphans: non_neg_integer()}} | {:error, term()}
  def reconcile_sandboxes(opts \\ []) do
    mechanisms = Keyword.get_lazy(opts, :mechanisms, &Lagrange.Hosting.Registry.mechanisms/0)

    results =
      Enum.map(mechanisms, fn {stack, module} -> reconcile_mechanism(stack, module) end)

    totals =
      Enum.reduce(results, %{reconciled: 0, orphans: 0}, fn
        {:ok, counts}, acc ->
          %{reconciled: acc.reconciled + counts.reconciled, orphans: acc.orphans + counts.orphans}

        {:error, _}, acc ->
          acc
      end)

    {:ok, totals}
  after
    settle(&Lagrange.Hosting.Beam.Placements.release_dead/0)
    settle(&Lagrange.Hosting.Beam.Placements.withdraw_stale_starts/0)
    settle(&Lagrange.Hosting.Beam.Placements.recount/0)
  end

  defp settle(step) do
    step.()
  rescue
    error -> Logger.error("hosting: #{inspect(step)} failed: #{Exception.message(error)}")
  end

  @doc """
  Stops what each mechanism runs that no live record claims: an unrecorded
  sandbox is terminated, one whose record reads `stopped` is stopped
  (`sandbox/FR-295`). Returns how many were stopped; records are untouched.
  """
  @spec stop_unclaimed(keyword()) :: non_neg_integer()
  def stop_unclaimed(opts \\ []) do
    opts
    |> Keyword.get_lazy(:mechanisms, &Lagrange.Hosting.Registry.mechanisms/0)
    |> Enum.map(fn {_stack, module} ->
      case ExSandbox.list_running(module) do
        {:ok, refs} -> terminate_orphans(module, refs) + stop_recorded_stopped(module, refs)
        {:error, _reason} -> 0
      end
    end)
    |> Enum.sum()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    with {:ok, counts} <- reconcile_sandboxes() do
      {:ok, counts}
    end
  end

  defp reconcile_mechanism(stack, module) do
    case ExSandbox.list_running(module) do
      {:ok, refs} ->
        reconciled = mark_absent(stack, module, refs)
        orphans = terminate_orphans(module, refs)

        {:ok, %{reconciled: reconciled, orphans: orphans}}

      {:error, reason} ->
        # ⚠️ A mechanism that cannot be queried is not evidence its sandboxes are gone:
        # skipped and logged, and the next run reconciles.
        Logger.warning(
          "cannot reconcile #{inspect(stack)}: #{inspect(reason)}. " <>
            "Records left untouched -- an unreachable mechanism is not an absent one."
        )

        {:error, reason}
    end
  end

  # `stopped` and ref-less records are excluded: a stopped sandbox is absent from
  # `list_running/0` by design, and a record with no ref is mid-provision.
  #
  # ⚠️ Unlisted is not gone: Docker lists only containers stamped with this host's
  # owner, so a record fails only when `status/1` reports it absent or stopped.
  defp mark_absent(stack, module, refs) do
    waiting = Lagrange.Hosting.Beam.Placements.waiting_ids()

    Lagrange.Hosting.SandboxRecord
    |> Ash.Query.filter(
      mechanism == ^stack and state in [:running, :starting, :provisioned] and
        not is_nil(mechanism_ref) and mechanism_ref not in ^refs and id not in ^waiting
    )
    |> Ash.read!(authorize?: false)
    |> Enum.filter(&gone?(module, &1))
    |> Enum.count(fn record ->
      case Ash.update(
             record,
             %{reason: :mechanism_error, detail: "absent from list_running/0 at reconciliation"},
             action: :mark_failed,
             authorize?: false
           ) do
        {:ok, _} ->
          true

        {:error, error} ->
          Logger.error("failed to mark #{record.id} failed: #{inspect(error)}")
          false
      end
    end)
  end

  defp gone?(module, record) do
    case ExSandbox.status(module, Lagrange.Hosting.SandboxRecord.to_sandbox(record)) do
      {:ok, state} -> state in [:absent, :stopped]
      {:error, _reason} -> false
    end
  end

  # Records in every state are consulted: a `stopped` record whose compute still
  # runs is attributable, and destroying it would delete a tenant's sandbox.
  defp terminate_orphans(module, refs) do
    recorded = recorded_refs(refs)

    refs
    |> Enum.reject(&MapSet.member?(recorded, &1))
    |> Enum.count(fn ref -> terminate_orphan(module, ref) end)
  end

  defp stop_recorded_stopped(_module, []), do: 0

  defp stop_recorded_stopped(module, refs) do
    Lagrange.Hosting.SandboxRecord
    |> Ash.Query.filter(mechanism_ref in ^refs and state == :stopped)
    |> Ash.read!(authorize?: false)
    |> Enum.count(fn record ->
      sandbox = %ExSandbox.Sandbox{
        id: record.id,
        owner_ref: record.owner_ref,
        template_ref: record.template_ref,
        mechanism_ref: record.mechanism_ref
      }

      Logger.warning(
        "stopping sandbox #{record.id} (#{record.mechanism_ref}): its record reads stopped"
      )

      match?({:ok, _}, ExSandbox.stop(module, sandbox))
    end)
  end

  defp recorded_refs([]), do: MapSet.new()

  # A `starting` record has not written its ref yet, and a mechanism that names
  # its sandbox by the record id lists that start before `mark_running` lands.
  defp recorded_refs(refs) do
    ids = for ref <- refs, {:ok, id} <- [Ecto.UUID.cast(ref)], do: id

    Lagrange.Hosting.SandboxRecord
    |> Ash.Query.filter(mechanism_ref in ^refs or (state == :starting and id in ^ids))
    |> Ash.Query.select([:id, :mechanism_ref, :state])
    |> Ash.read!(authorize?: false)
    |> Enum.flat_map(fn
      %{state: :starting} = record -> [record.mechanism_ref, record.id]
      record -> [record.mechanism_ref]
    end)
    |> MapSet.new()
  end

  defp terminate_orphan(module, ref) do
    # ⚠️ Only the ref is known, so the enforced keys are `nil`: a fabricated
    # `owner_ref` would attribute this termination to a tenant.
    sandbox = %ExSandbox.Sandbox{
      id: nil,
      owner_ref: nil,
      template_ref: nil,
      mechanism_ref: ref
    }

    case ExSandbox.destroy(module, sandbox) do
      :ok ->
        Logger.warning("terminated unrecorded sandbox #{ref}")
        record_orphan_termination(ref, :ok)
        true

      {:error, reason} = failed ->
        Logger.warning("could not terminate orphan #{inspect(ref)}: #{inspect(reason)}")
        record_orphan_termination(ref, failed)
        false
    end
  end

  # An orphan has no discoverable owner, and the sentinel says so.
  defp record_orphan_termination(ref, result) do
    Lagrange.Hosting.OperationLog.record(
      :destroy,
      %{
        owner_ref: "unattributable",
        duration_ms: 0,
        occurred_at: DateTime.utc_now(),
        failure_detail: "terminated unrecorded sandbox #{inspect(ref)}"
      },
      result,
      &{:mechanism_error, inspect(&1)}
    )
  end
end
