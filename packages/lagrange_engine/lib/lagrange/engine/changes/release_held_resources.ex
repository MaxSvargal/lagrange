defmodule Lagrange.Engine.Changes.ReleaseHeldResources do
  @moduledoc """
  Lets go of everything a run held, as part of the actions that end or
  release it.

  An `AshOban` trigger runs an action, not a domain function, so the teardown lives
  on `:cancel` and `:release` themselves: a trigger-cancelled run must not keep its
  jobs queued, its processes alive, its gate open or its sandbox running.

  The five steps run in `Lagrange.Engine.Teardown`'s order (jobs, design, agents,
  gate, sandbox) through its own step functions, and each tolerates having
  already run.

  ## `after_transaction`, not `after_action`

  As in `Lagrange.Engine.Changes.ReapInvocation`: a rollback does not undo a sandbox
  destroy. The steps run once the primary write has committed.

  ## The primary action never fails on a teardown failure

  A run told to stop records that it stopped even when a step fails; the
  failure is logged. The sandbox is hosting's to release and retry
  (`sandbox/FR-251`): the ending detaches the run with its release due.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Teardown

  @impl true
  def change(changeset, _opts, _context) do
    # ⚠️ `after_commit` and the never-fail posture come from
    # `Lagrange.Engine.Changes.Release`.
    Release.after_commit(changeset, &release_held/1,
      describe: &"run #{&1.id} did not fully release"
    )
  end

  @impl true
  def atomic(changeset, opts, _context) do
    # In `Run`'s terminal tail, see `Lagrange.Engine.Changes.TerminalTail`.
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "releasing what a run held cancels jobs and may destroy a sandbox -- see this module"
    )
  end

  defp release_held(run) do
    opts = [authorize?: false]

    []
    |> collect(:jobs, fn -> Teardown.release_jobs(run.id, Teardown.cancelling_job_states()) end)
    |> collect(:design, fn -> Teardown.end_design_phase(run, opts) end)
    |> collect(:agents, fn -> Teardown.stop_agents(run, opts) end)
    |> collect(:gate, fn -> Teardown.cancel_open_gate(run, opts) end)
    |> collect(:sandbox, fn -> Teardown.release_sandbox(run) end)
    |> case do
      [] -> :ok
      failures -> {:error, Enum.reverse(failures)}
    end
  end

  defp collect(failures, label, step) do
    case step.() do
      :ok -> failures
      {:ok, _value} -> failures
      {:error, reason} -> [{label, reason} | failures]
    end
  end
end
