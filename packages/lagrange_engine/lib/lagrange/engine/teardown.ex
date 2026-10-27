defmodule Lagrange.Engine.Teardown do
  @moduledoc """
  Letting go of everything a run held.

  ## Every step runs; failures are collected

  Not a `with` chain, like the sandbox teardown: the resources are
  independent, so an unreachable queue is no reason to leave a sandbox running.
  Every step tolerates having already been done.

  ## Order

      jobs  ->  agents  ->  gate  ->  sandbox

  Compute stops first, since everything after it may still be in use by a
  stage.

  ## ⚠️ Provisioned sandboxes only

  The sandbox is hosting's to release and retry (`sandbox/FR-251`): a
  sandbox the run provisioned is released, one it attached to is left. Two
  runs can attach to one environment, so the attachment's `provisioned?`
  decides, never inference.

  A `completed` or `failed` run keeps the sandbox it provisioned, so a person
  can look at what the run left.
  """
  @moduledoc tier: :internal

  require Logger

  import Ecto.Query, only: [where: 3]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Runtime
  alias Lagrange.AshOpts

  # ⚠️ `executing` is here and is **not** in `suspending_states/0`. See that
  # function -- the difference is the whole reason these are two lists.
  @cancelling_job_states ["available", "scheduled", "retryable", "executing"]

  @suspending_job_states ["available", "scheduled", "retryable"]

  @doc """
  The job states a **cancellation** releases. See `suspending_states/0` for
  the narrower list a suspension uses instead.
  """
  @spec cancelling_job_states() :: [String.t()]
  def cancelling_job_states, do: @cancelling_job_states

  @doc """
  Stops the processes a run still holds. Public for
  `Lagrange.Engine.Changes.ReleaseHeldResources`.
  """
  @spec stop_agents(Run.t(), keyword()) :: :ok | {:error, term()}
  def stop_agents(%Run{} = run, opts), do: do_stop_agents(run, opts)

  @doc """
  Cancels a run's open `Gate`, if it has one. See
  `stop_agents/2` on why this is public.
  """
  @spec cancel_open_gate(Run.t(), keyword()) :: :ok | {:error, term()}
  def cancel_open_gate(%Run{} = run, opts), do: do_cancel_open_gate(run, opts)

  @doc """
  Tells the product `run` ended (`lifecycle on_run_ended`), before the agents
  stop, so none of its work outlives the teardown waiting for a sweep.
  """
  @spec end_design_phase(Run.t(), keyword()) :: :ok | {:error, term()}
  def end_design_phase(%Run{} = run, opts),
    do: Pipelines.call(Pipelines.lifecycle(run), :on_run_ended, [run, opts], :ok)

  @doc """
  Leaves the sandbox `run` provisioned to hosting's release sweep
  (`sandbox/FR-251`): an attachment the ending left attached is detached
  with its release due. See `stop_agents/2` on why this is public.
  """
  @spec release_sandbox(Run.t()) :: :ok | {:error, term()}
  def release_sandbox(%Run{} = run) do
    opts = Lagrange.Engine.Changes.HoldEnvironment.holder_opts(run)

    case Lagrange.Engine.Workspace.holder_attachment(run.id, opts) do
      {:ok, %{detached_at: nil}} ->
        with {:ok, _detached} <-
               Lagrange.Engine.Workspace.detach_holder(run.id, [release?: true] ++ opts),
             do: :ok

      {:ok, _none_or_detached} ->
        :ok

      {:error, error} ->
        {:error, error}
    end
  end

  @doc """
  Stops the model invocation `run_id` still has in flight, if any, on every
  node.

  ⚠️ Called from two places that are not alternatives:
  `Lagrange.Engine.Changes.ReapInvocation` after the terminal transition commits,
  and `release/2` for a run released later. Both are idempotent.

  Logged when this node has an invocation in flight, so a mid-call cancel and a
  bound that left work behind can be counted.
  """
  @spec reap_invocation(String.t()) :: :ok
  def reap_invocation(run_id) when is_binary(run_id) do
    if Runtime.invocation(run_id) != :none do
      Logger.warning(
        "agents: run #{run_id} ended with a model invocation still in flight; " <>
          "the invocation is being stopped so it cannot bill against a terminated run"
      )
    end

    Runtime.stop(run_id)
  end

  @doc """
  Stamps every directive still pending for `run_id` as undelivered.

  A terminal run has no boundary left to deliver at. Stamped rather than
  deleted, because the person is owed the answer that it never arrived, and
  rather than left pending, which would claim it is still on its way.

  ⚠️ Called from inside the terminal transition's transaction (see
  `Lagrange.Engine.Changes.AbandonDirectives`), so an ending that rolls back
  leaves the sentences deliverable at the boundary the retried run reaches.
  """
  @spec abandon_directives(String.t(), keyword()) :: :ok | {:error, term()}
  def abandon_directives(run_id, opts \\ []) when is_binary(run_id) do
    case Lagrange.Engine.Directives.abandon_pending(run_id, AshOpts.take_or_unauthorized(opts)) do
      {:ok, _abandoned} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Queues the start of the oldest brief held behind `run`, if one is held.

  A run that ends frees its conversation, and a brief the person held while
  it worked is owed a start. Enqueued rather than started here: the ending's
  transaction is the wrong place to admit a run, and the job only becomes
  visible when the ending commits.

  ⚠️ Called from inside the terminal transition's transaction, beside
  `abandon_directives/2` (see `Lagrange.Engine.Changes.AbandonDirectives`), so an
  ending that rolls back queues nothing. A thread with nothing held queues
  nothing either -- every run ends, and almost none has a brief behind it.
  """
  @spec queue_held_brief(Run.t(), keyword()) :: :ok | {:error, term()}
  def queue_held_brief(run, opts \\ [])
  def queue_held_brief(%Run{thread_id: nil}, _opts), do: :ok

  def queue_held_brief(%Run{} = run, opts) do
    read = Keyword.put(AshOpts.take_or_unauthorized(opts), :query, limit: 1, select: [:id])

    with {:ok, [_held]} <- Engine.list_held_messages(run.thread_id, read),
         {:ok, _job} <- queue(run) do
      :ok
    else
      {:ok, []} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp queue(run) do
    Pipelines.call(
      Pipelines.lifecycle(run),
      :queue_held_brief,
      [run.thread_id, run.tenant_id],
      {:ok, :none}
    )
  end

  @doc """
  Cancels the queued work of one run.

  `states` decides which jobs, and the two callers pass different lists for a
  reason neither can infer from the other -- see `suspending_states/0`.

  `:except` is a list of worker module names to spare, for the jobs whose whole
  purpose is to outlive the park -- see `suspension_survivors/0`.
  """
  @spec release_jobs(String.t(), [String.t()], keyword()) :: :ok
  def release_jobs(run_id, states, opts \\ []) when is_binary(run_id) and is_list(states) do
    except = Keyword.get(opts, :except, [])

    query =
      Oban.Job
      |> where([j], j.state in ^states)
      |> where([j], fragment("?->>'run_id' = ?", j.args, ^run_id))
      |> where([j], j.worker not in ^except)

    # ⚠️ No error branch: `Oban.cancel_all_jobs/1` returns `{:ok, integer()}` or
    # raises, which the `rescue` handles.
    {:ok, _count} = Oban.cancel_all_jobs(query)
    :ok
  rescue
    # Oban is not running in every context that cancels a run -- a unit test, a
    # console. Losing the queue is not losing correctness: `StageWorker`
    # refuses a run that is not `:running` with
    # `{:cancel, {:run_not_executable, id, state}}`, so a surviving job wakes,
    # finds the run terminal, and cancels itself.
    error ->
      Logger.warning("agents: could not reach Oban to release run #{run_id}: #{inspect(error)}")
      :ok
  end

  @doc """
  The workers a suspension leaves running, where a cancellation takes them:
  the configured pipeline's `lifecycle survivors`. Without them a park on a
  gate cancels the job waiting for that gate.
  """
  @spec suspension_survivors() :: [String.t()]
  def suspension_survivors, do: Pipelines.survivors()

  @doc """
  The job states a **suspension** cancels.

  ⚠️ Excludes `executing`, where cancellation includes it: a gate is opened
  from **inside** its stage, so the executing job is the caller. A
  cancellation comes from outside and must stop the running job too.
  """
  @spec suspending_states() :: [String.t()]
  def suspending_states, do: @suspending_job_states

  # --- steps -----------------------------------------------------------------

  # A run that is over holds no process.
  #
  # ⚠️ The stage's task owns its registered invocation, so reaping the
  # invocation stops the stage; a stage not invoking has nothing to stop.
  #
  # Usually the terminal transition already reaped it; `:release` also
  # reaps runs that ended on a node since restarted.
  defp do_stop_agents(%Run{} = run, _opts) do
    _ = reap_invocation(run.id)
    :ok
  end

  # A cancelled run must leave no gate open behind it: the `:expire` sweep would
  # find it on every pass, and a decision for it would resume an ended run.
  defp do_cancel_open_gate(%Run{} = run, opts) do
    # ⚠️ `not_found_error?: false`: the `get?: true` read raises by default, and
    # no open gate is the ordinary case, not a partial release.
    case Engine.open_gate_for_run(
           run.id,
           [not_found_error?: false] ++ AshOpts.take_or_unauthorized(opts)
         ) do
      {:ok, nil} ->
        :ok

      {:ok, gate} ->
        case Engine.cancel_gate(gate, %{}, AshOpts.take_or_unauthorized(opts)) do
          {:ok, _gate} ->
            :ok

          # Someone decided or expired it between the read and the write. The
          # gate is not open, which is the only thing this step wanted.
          {:error, reason} ->
            if Lagrange.Engine.Transitions.refused?(reason), do: :ok, else: {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end
end
