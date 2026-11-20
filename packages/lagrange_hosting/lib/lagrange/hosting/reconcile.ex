defmodule Lagrange.Hosting.Reconcile do
  @moduledoc """
  Makes recorded state agree with what the mechanism actually runs.

  ## Two directions, and the second is the one easy to forget

  | Direction | What it means | What it costs to ignore |
  |---|---|---|
  | Recorded running, mechanism says absent | The sandbox died without telling anyone | The record says `running` forever, so routing keeps sending traffic to nothing |
  | Mechanism running, nothing recorded | A provision crashed after starting compute, or a record was lost | The sandbox runs **unattributably** — unbillable, unauditable, and invisible to every capacity query |

  The first direction is the one every implementation has. The second is why
  `list_running/0` exists as a mechanism callback at all: nothing in the happy
  path calls it, and without it the registry cannot discover what it never
  knew about.

  ## Orphans are terminated, not adopted

  An unrecorded sandbox cannot be adopted into the registry, because the
  registry row needs an owner and there is no way to learn one — the
  mechanism returns an opaque ref. Inventing an owner would attribute
  someone's compute to the wrong tenant, which is worse than reclaiming it.
  So it is terminated and the termination is recorded.

  ## Why this is a backstop rather than the mechanism

  The provisioning saga closes the window on in-process failures. This closes
  the window on failures that killed the process — a host that dies
  mid-provision leaves resources no compensation will ever run for. Both are
  needed, and neither substitutes for the other.

  ## Timing

  Recorded status must stay within a bound on how *stale* a record may be,
  not a claim about how long this job takes. The schedule that meets it is
  the host's to configure; this module reconciles once per invocation.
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
        # A mechanism that cannot be queried is **not** evidence that its
        # sandboxes are gone. Marking them failed here would report every
        # sandbox on a briefly-unreachable host as dead, and routing would stop
        # serving sandboxes that are running perfectly well. Skipped and logged;
        # the next run reconciles.
        Logger.warning(
          "cannot reconcile #{inspect(stack)}: #{inspect(reason)}. " <>
            "Records left untouched -- an unreachable mechanism is not an absent one."
        )

        {:error, reason}
    end
  end

  # Records this mechanism owns that the registry believes are live and the
  # mechanism does not list, compared in the query against `list_running/0`'s
  # refs. `stopped` is excluded on purpose: a stopped sandbox is *correctly*
  # absent from `list_running/0`, and marking it failed would turn every
  # intentional stop into a fault.
  #
  # A record with no ref has not reached the mechanism yet -- it is
  # mid-provision, not missing. Treating it as absent would have reconciliation
  # fail sandboxes that are still being created.
  #
  # Unlisted is not gone: Docker lists only the containers stamped with this
  # host's owner, and one created before the stamp runs unlisted. A record
  # fails only when the mechanism's `status/1` reports it absent or stopped;
  # `:unknown` or an error leaves it for the next run.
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

  # A ref running under this mechanism that no record claims. Records in every
  # state are consulted, not just the live ones: a sandbox recorded as `stopped`
  # whose compute is somehow still running is a bug, but it is an attributable
  # one, and destroying it here would be reconciliation deleting a tenant's
  # sandbox on the strength of a state disagreement.
  #
  # Only the refs the mechanism listed are looked up, not every ref the
  # registry has ever recorded, so the read is the size of this host's fleet.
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
    # Only the ref is known -- there is no id, no owner, no template. Those
    # fields are `@enforce_keys` on the struct, so they must be given, and they
    # are given as `nil` rather than as plausible-looking values: a fabricated
    # `owner_ref` would flow into telemetry and attribute this termination to a
    # tenant that never owned it. `nil` says "not known", which is true, and is
    # the only thing that is.
    #
    # The mechanism needs only `mechanism_ref` to identify what to destroy --
    # that is what makes the ref the mechanism's own handle.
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

  # `owner_ref` is required on an operation record, and an orphan has no
  # discoverable owner -- that is what makes it an orphan. The sentinel says so
  # explicitly rather than leaving the field blank, so an auditor reading the
  # row learns that attribution was impossible rather than that it was omitted.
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
