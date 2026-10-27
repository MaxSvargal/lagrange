defmodule Lagrange.Engine.Changes.EmitTerminalEvent do
  @moduledoc """
  Emits a run's `:terminal` event as part of the transition that ends it.

  Attached to all four terminal transitions, so exactly-one-terminal is a property of
  terminating, not of the caller: a view that never receives one shows the run as in
  progress forever, indistinguishable from a slow run.

  | | Hook | If it fails |
  |---|---|---|
  | Write the event row | `after_action`, inside the transaction | the transition rolls back |
  | Put it on the bus | `after_transaction`, after the commit | logged; the row is durable |

  The row and the run's state commit together, and no subscriber hears of a terminal
  state a rollback could undo, which is why the insert passes `fan_out?: false`.

  ⚠️ A failed emit fails the transition, unlike `Lagrange.Engine.Roles.Base`, which logs
  and continues: a run recorded `:completed` with no terminal event cannot be repaired
  later, because nothing knows it is missing. The bus stays best-effort.

  ## The harness's account

  `complete` and `fail` take an optional `harness` map (what the child said about the
  ending), merged as `"harness"` only when supplied: no key means nobody reported.
  `cancel` and `expire` take no such argument.

  ⚠️ Nothing branches on it: `state`, `terminal_cause` and `failed_stage` stay the
  platform's answer, so a disagreement stays legible. Usage and cost belong to metering.

  ## The failure notification

  A run that reached `:failed` asks `Lagrange.Engine.Tenants.notify_run_failure/1`
  from the same `after_action`: once per failure, because the transaction commits once
  (so the worker has no uniqueness rule), and nothing on a rollback. Keyed on the state
  reached, not the transition, so a new terminal transition stays silent.
  A refused enqueue is logged and never fails the termination.

  `authorize?: false`: the enclosing action already authorized the termination, and a
  run ended by the reconciler, which has no tenant actor, must still emit.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Logger

  alias Lagrange.Engine.Changes.Announce
  alias Lagrange.Engine.Tenants

  @impl true
  def change(changeset, _opts, _context) do
    # ⚠️ `warn_on_transaction_hooks?` is off because the announcement is queued, not
    # published, when a surrounding transaction owns the boundary (see
    # `Lagrange.Engine.Changes.EmitRunEvent`).
    changeset
    |> Ash.Changeset.set_context(%{warn_on_transaction_hooks?: false})
    |> Ash.Changeset.after_action(&persist/2)
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, run} = result ->
        run_stopped(run)
        result

      _changeset, result ->
        result
    end)
    # The fan-out, the re-read and the never-fail posture come from
    # `Lagrange.Engine.Changes.Announce`, shared with `Lagrange.Engine.Changes.SuspendRun`.
    |> Announce.after_commit(:terminal,
      run_id: & &1.id,
      subject: &"run #{&1.id} terminated"
    )
  end

  # Needs the run as it was to write the event, so never atomic where it
  # applies. In `Run`'s terminal tail it must still answer the other
  # updates; see `Lagrange.Engine.Changes.TerminalTail`.
  @impl true
  def atomic(changeset, opts, _context) do
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "the terminal event is written from the run as the transition left it -- see this module"
    )
  end

  defp run_stopped(run) do
    flow = Map.get(run, :pipeline)
    micros = DateTime.diff(Lagrange.Engine.Clock.now(), run.inserted_at, :microsecond)

    Lagrange.Resource.Span.emit(
      [:lagrange, :flow, flow, :run, :stop],
      %{duration: System.convert_time_unit(micros, :microsecond, :native)},
      Lagrange.Resource.Span.metadata(%{
        flow: flow,
        run_id: run.id,
        tenant_id: run.tenant_id,
        outcome: if(run.state == :completed, do: :ok, else: :error)
      })
    )
  end

  defp persist(changeset, run) do
    attrs = %{
      run_id: run.id,
      kind: :terminal,
      fan_out?: false,
      payload:
        changeset
        |> harness_account(%{
          state: run.state,
          terminal_cause: run.terminal_cause,
          failed_stage: run.failed_stage,
          spent_usd: run.spent_usd
        })
        |> failure_detail(changeset)
    }

    case Lagrange.Engine.emit_run_event(attrs, authorize?: false) do
      {:ok, _event} -> {:ok, notify_failure(run)}
      {:error, reason} -> {:error, reason}
    end
  end

  # Guarded on the state the run reached rather than on the
  # transition that ran, and swallowing a refused enqueue — see the moduledoc
  # section for both, and for why this is the hook the job is raised from.
  defp notify_failure(%{state: :failed} = run) do
    case raise_notification(run) do
      :ok ->
        run

      {:error, reason} ->
        Logger.warning(
          "run #{run.id} failed but its notification could not be raised: #{inspect(reason)}"
        )

        run
    end
  end

  defp notify_failure(run), do: run

  # ⚠️ `Oban.insert/1` refuses in two shapes. One that never reaches PostgreSQL (no
  # Oban instance, a rejected changeset) is swallowed and the transition commits.
  #
  # ⚠️ One that reaches PostgreSQL fails the termination anyway: Oban's nested
  # `DBConnection.transaction` marks the outer one failed, past any `rescue`.
  # The enqueue stays inside so a rollback never leaves a mail behind.
  defp raise_notification(run) do
    case Tenants.notify_run_failure(%{
           run_id: run.id,
           project_id: run.project_id,
           tenant_id: run.tenant_id
         }) do
      {:ok, _job} -> :ok
      {:error, reason} -> {:error, reason}
    end
  rescue
    exception -> {:error, exception}
  end

  # ⚠️ `Ash.Changeset.get_argument/2` answers `nil` for an argument the action does
  # not declare, so one clause serves all four transitions: `cancel` and `expire` add
  # no key.
  defp failure_detail(payload, changeset) do
    case Ash.Changeset.get_argument(changeset, :detail) do
      detail when is_map(detail) and map_size(detail) > 0 -> Map.put(payload, :detail, detail)
      _absent -> payload
    end
  end

  defp harness_account(changeset, payload) do
    case Ash.Changeset.get_argument(changeset, :harness) do
      account when is_map(account) -> Map.put(payload, :harness, account)
      _absent -> payload
    end
  end
end
