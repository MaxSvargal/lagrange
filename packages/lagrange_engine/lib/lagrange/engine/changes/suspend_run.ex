defmodule Lagrange.Engine.Changes.SuspendRun do
  @moduledoc """
  Parks a run and announces its gate, as part of opening one.

  Suspending at a gate, holding no execution capacity and announcing what is
  awaited are one operation. See
  `Lagrange.Engine.Gate` on why splitting them across two caller writes has
  no safe ordering.

  ## What a parked run releases, and who releases it

  | Held | Released by | Why here or there |
  |---|---|---|
  | its Oban jobs | this module | nothing else knows the run just stopped being runnable |
  | its stage process | the stage itself, which returns once its gate is open (`Lagrange.Engine.StageRunner`) | the gate is opened **from inside** that stage; stopping it here would kill the caller mid-call |
  | its tenant's cap slot | `ReleaseTenantSlot`, on `:park` | a parked run is not executing |

  ⚠️ A parked run holds no process and no cap slot, so a tenant with runs
  waiting at gates keeps its capacity.

  Cancelling the jobs is best-effort: `StageWorker` cancels itself on a run that
  is not `:running`, while failing the suspension over a queue write would leave
  the gate closed and the run executing past the point a person was meant to decide.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.Announce
  alias Lagrange.Engine.Teardown

  @impl true
  def change(changeset, _opts, _context) do
    # ⚠️ `warn_on_transaction_hooks?` is off because the announcement is queued, not
    # published, when a surrounding transaction owns the boundary (see
    # `Lagrange.Engine.Changes.EmitRunEvent`).
    changeset
    |> Ash.Changeset.set_context(%{warn_on_transaction_hooks?: false})
    |> Ash.Changeset.after_action(&park/2)
    # ⚠️ `Lagrange.Engine.Changes.Announce` -- the same hook
    # `Lagrange.Engine.Changes.EmitTerminalEvent` attaches, with this transition's
    # kind and subject.
    |> Announce.after_commit(:gate_opened,
      run_id: & &1.run_id,
      subject: &"gate #{&1.id} opened"
    )
  end

  defp park(_changeset, gate) do
    with {:ok, run} <- Ash.get(Lagrange.Engine.Run, gate.run_id, authorize?: false),
         {:ok, _run} <- Lagrange.Engine.park_run(run, %{}, authorize?: false),
         {:ok, _event} <- emit_gate_opened(gate) do
      release_jobs(gate.run_id)
      {:ok, gate}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  # Written inside the transaction with fan-out declined, then published after
  # the commit, as in `Lagrange.Engine.Changes.EmitTerminalEvent`.
  defp emit_gate_opened(gate) do
    Lagrange.Engine.emit_run_event(
      %{
        run_id: gate.run_id,
        kind: :gate_opened,
        stage_id: gate.stage_id,
        fan_out?: false,
        payload: %{
          gate_id: gate.id,
          kind: gate.kind,
          awaited: gate.awaited,
          expires_at: gate.expires_at
        }
      },
      authorize?: false
    )
  end

  # ⚠️ `Teardown.suspending_states/0` **excludes** `executing`: the stage opening the
  # gate is the executing job, and cancelling it would kill it mid-call.
  #
  # ⚠️ `Teardown.suspension_survivors/0` spares a job snoozing *because* this gate is
  # open. See both functions for the other half of each asymmetry.
  defp release_jobs(run_id) do
    Teardown.release_jobs(run_id, Teardown.suspending_states(),
      except: Teardown.suspension_survivors()
    )
  end
end
