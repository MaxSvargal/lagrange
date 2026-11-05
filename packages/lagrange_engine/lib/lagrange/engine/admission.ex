defmodule Lagrange.Engine.Admission do
  @moduledoc """
  Which of a tenant's waiting runs starts next, and whether there is room for it.

  Two questions, answered in this order and never merged:

      1. is it this run's turn?      -- fairness
      2. is there a free slot?       -- capacity

  Merged, the room goes to whichever job woke first.

  ## The ring

  Waiting threads form a **ring** ordered by id, admitted after the cursor,
  wrapping: with N waiting, each is admitted once every N admissions, which
  bounds starvation (excluding only the last admitted thread does not). The
  window is the free slots, not one (`turn?/4`).

  The cursor advances on a failed start too: advancing only on success would
  keep selecting the same blocked run while every other thread waited.

  ## A pipeline that takes no slot

  A run of a pipeline whose capacity says `holds_tenant_slot?: false`
  (`agents/FR-397`) is admitted at once and takes no turn in the ring.

  ## Waiting is a state, not a queue

  An over-cap run is the row in `:admitted` with its Oban job snoozing; cancel
  while waiting is the ordinary `:cancel`, with no slot to give back.

  ## ⚠️ `release/1` passes `authorize?: false`, and only it

  It runs inside `Lagrange.Engine.Changes.ReleaseTenantSlot`, in the authorized
  transition ending a run; deriving it from the actor would leave a run the
  reconciler ended holding its slot forever.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.TenantAdmission
  alias Lagrange.Engine.Transitions

  @type refusal :: :at_capacity | :not_my_turn

  @doc """
  Takes a slot for `run`, or says why not.

  `{:error, :not_my_turn}` and `{:error, :at_capacity}` both mean *wait and try
  again*, but say different things about the tenant: a fairness delay is not a
  capacity shortage.
  """
  @spec claim(Run.t(), keyword()) :: :ok | {:error, refusal() | term()}
  def claim(%Run{} = run, opts) do
    if Pipelines.holds_tenant_slot?(run), do: reserve_turn(run, opts), else: :ok
  end

  defp reserve_turn(run, opts) do
    with {:ok, admission} <- open(run.tenant_id, opts),
         {:ok, free} <- free_slots(admission),
         :ok <- turn?(run, admission, free, opts) do
      reserve(admission, run.thread_id, opts)
    end
  end

  @doc """
  Takes a slot back for a run resuming from a gate.

  ⚠️ **No cap check, and no cursor move.** A parked run gave its slot up so it
  would not count against the cap; taking it back is the other end of that.
  Subjecting it to the cap would let another thread's volume expire a person's
  decision. Cost: a tenant can exceed its cap by the runs resuming at once.
  """
  @spec occupy(Run.t(), keyword()) :: :ok | {:error, term()}
  def occupy(%Run{} = run, opts) do
    if Pipelines.holds_tenant_slot?(run), do: take_back(run, opts), else: :ok
  end

  defp take_back(run, opts) do
    with {:ok, admission} <- open(run.tenant_id, opts),
         {:ok, _admission} <- Engine.occupy_run_slot(admission, %{}, opts) do
      :ok
    end
  end

  @doc """
  Gives back the slot `run` was holding. See the moduledoc on `authorize?: false`.
  """
  @spec release(Run.t()) :: :ok | {:error, term()}
  def release(%Run{} = run) do
    with {:ok, admission} <- open(run.tenant_id, authorize?: false),
         {:ok, _admission} <- Engine.release_run_slot(admission, %{}, authorize?: false) do
      :ok
    end
  end

  @doc """
  Sets a tenant's counter to what its runs actually hold.

  The counter and the runs' `holds_tenant_slot?` flags represent one quantity;
  this converges them and returns the count it wrote. It writes
  unconditionally: a compare-then-write is the race this area avoids.
  """
  @spec reconcile(Ash.UUID.t(), keyword()) :: {:ok, non_neg_integer()} | {:error, term()}
  def reconcile(tenant_id, opts) when is_binary(tenant_id) do
    with {:ok, admission} <- open(tenant_id, opts),
         {:ok, holders} <- Engine.list_slot_holders(tenant_id, opts),
         count = length(holders),
         {:ok, _admission} <- Engine.reconcile_run_slots(admission, count, %{}, opts) do
      {:ok, count}
    end
  end

  @doc """
  The tenant's admission row, opened if this is the first time it is needed.
  """
  @spec open(Ash.UUID.t(), keyword()) :: {:ok, TenantAdmission.t()} | {:error, term()}
  def open(tenant_id, opts) when is_binary(tenant_id) do
    Engine.open_tenant_admission(%{tenant_id: tenant_id}, opts)
  end

  # --- internals -------------------------------------------------------------

  # ⚠️ A refusal here is `StaleRecord` (the `UPDATE`'s filter matched no row):
  # someone else got there first. `Lagrange.Engine.Transitions.refused?/1` is the
  # one definition of that fact; do not match on the struct here.
  defp reserve(admission, thread_id, opts) do
    case Engine.reserve_run_slot(admission, thread_id, %{}, opts) do
      {:ok, _admission} ->
        :ok

      {:error, reason} ->
        if Transitions.refused?(reason), do: {:error, :at_capacity}, else: {:error, reason}
    end
  end

  # ⚠️ A read that decides nothing that matters: the authoritative cap is the
  # `WHERE` in `Lagrange.Engine.Changes.ReserveRunSlot`. Stale, it can make a run
  # wait one interval longer, never admit one over the bound.
  #
  # It sizes the fairness window, and reports `:at_capacity` rather than
  # `:not_my_turn` when the tenant is full.
  defp free_slots(%TenantAdmission{concurrent_run_cap: cap, active_runs: active}) do
    case cap - active do
      free when free > 0 -> {:ok, free}
      _none -> {:error, :at_capacity}
    end
  end

  # ⚠️ The window is the free slots, not one: a one-at-a-time turn makes
  # admissions serial, so a burst fills one slot per snooze interval while the
  # capacity sits idle.
  #
  # The window is the ring's *next* n threads, not the oldest n runs, so the
  # ordering holds; it cannot over-admit, because `free` is advisory.
  defp turn?(%Run{} = run, %TenantAdmission{} = admission, free, opts) do
    case Engine.list_waiting_runs(run.tenant_id, opts) do
      {:ok, waiting} ->
        waiting
        |> ring_window(admission.last_admitted_thread_id, free)
        |> Enum.any?(&(&1.id == run.id))
        |> case do
          true -> :ok
          # Includes nothing waiting at all (cancelled or started meanwhile); the
          # caller's own transition refuses it for the real reason.
          false -> {:error, :not_my_turn}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  # The next `n` runs in ring order: waiting threads sorted by id, rotated past
  # the cursor, each thread's oldest run.
  #
  # ⚠️ One run **per thread**: the oldest n overall would hand a whole burst to
  # the thread that submitted it.
  defp ring_window(waiting, cursor, n) do
    waiting
    |> Enum.map(& &1.thread_id)
    |> Enum.uniq()
    |> Enum.sort()
    |> rotate_after(cursor)
    |> Enum.take(n)
    |> Enum.map(fn thread_id -> Enum.find(waiting, &(&1.thread_id == thread_id)) end)
  end

  defp rotate_after(threads, nil), do: threads

  # ⚠️ `<=` and not `<`: the cursor names the thread admitted last, and putting
  # it first would give it the next slot too. It comes round again at the end.
  defp rotate_after(threads, cursor) do
    {taken, remaining} = Enum.split_while(threads, &(&1 <= cursor))
    remaining ++ taken
  end
end
