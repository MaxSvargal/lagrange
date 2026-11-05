if Mix.env() == :test do
  defmodule Lagrange.Engine.Port.Conformance.LiveDriver do
    @moduledoc """
    Drives `Lagrange.Engine.Port.Live` for the conformance suite.

    A real tenant, a real project, a real thread, and events written by the same
    action a role calls. See `Lagrange.Engine.Port.Conformance.Driver` on why the
    suite drives emission directly rather than running a pipeline per check.

    ⚠️ Oban is `testing: :manual` in this environment, so the job
    `Lagrange.Engine.Port.Live.start_run/3` enqueues is inserted and not executed.
    That is what makes the checks deterministic: a run under test emits exactly
    what the driver emits, and nothing arrives from a stage that happened to make
    progress mid-assertion.
    """
    @moduledoc tier: :internal
    @behaviour Lagrange.Engine.Port.Conformance.Driver

    require Ash.Query

    alias Lagrange.Engine
    alias Lagrange.Engine.Run
    alias Lagrange.Engine.Events
    alias Lagrange.Engine.Gates
    alias Lagrange.Engine.RunEvent
    alias Lagrange.Engine.Test.Glue

    @impl true
    def setup_conformance do
      {tenant, scope} = Glue.impl().tenant()
      project = Glue.impl().project(tenant.id)
      thread = Engine.open_thread!(tenant.id, project.id, %{title: "conformance"}, scope: scope)

      %{scope: scope, thread_id: thread.id, tenant: tenant, project: project}
    end

    @impl true
    def emit(run_id, kind, payload, opts) do
      attrs = %{
        run_id: run_id,
        kind: kind,
        payload: payload,
        fan_out?: Keyword.get(opts, :deliver, true)
      }

      case Engine.emit_run_event(attrs, authorize?: false) do
        {:ok, event} -> {:ok, event.seq}
        other -> other
      end
    end

    @impl true
    def replay(run_id, seq) do
      query =
        RunEvent
        |> Ash.Query.filter(run_id == ^run_id and seq == ^seq)
        |> Ash.Query.limit(1)

      case Ash.read_one(query, authorize?: false) do
        {:ok, %RunEvent{} = event} ->
          _ = Events.publish(event)
          :ok

        _other ->
          {:error, {:event_not_recorded, run_id, seq}}
      end
    end

    @impl true
    def terminate(run_id, cause) do
      with {:ok, run} <- Ash.get(Run, run_id, authorize?: false),
           {:ok, run} <- ensure_running(run),
           {:ok, _run} <- Engine.fail_run(run, cause, %{}, authorize?: false) do
        :ok
      end
    end

    # `:admitted` cannot transition to `:failed` -- only to `:cancelled`, and
    # every cancel cause names a person or a tenant. A run the suite is about to
    # fail must therefore be started first, which is also the honest account:
    # nothing fails before it runs.
    defp ensure_running(%Run{state: :admitted} = run),
      do: Engine.start_run(run, %{}, authorize?: false)

    defp ensure_running(run), do: {:ok, run}

    # ⚠️ Real as of Phase 5. These returned `{:error, {:unimplemented, _}}` while
    # `Gate` did not exist, and check 4 never reached them -- the suite
    # stopped at `supply_decision/3`'s own refusal. Now it runs.
    #
    # A gate needs a **stage** to hang from (`FR-053` resumes at the stage after
    # it), and the run the suite starts has none, because Oban is `:manual` here
    # and no worker has begun one. So one is begun -- through the same action a
    # worker calls, not by inserting a row.
    @impl true
    def open_gate(run_id, awaited) do
      with {:ok, run} <- Ash.get(Run, run_id, authorize?: false),
           {:ok, run} <- ensure_running(run),
           {:ok, stage} <- ensure_stage(run),
           {:ok, _gate} <-
             Gates.open(stage, :briefing_answers, awaited: awaited, authorize?: false) do
        :ok
      end
    end

    @impl true
    def expire_gate(run_id) do
      # ⚠️ Backdated rather than slept through. `expires_at` is compared by the
      # database at sweep time, so moving the deadline into the past is the same
      # observation the sweep would make an hour later -- and a test that waits
      # for a real deadline either takes an hour or proves the deadline is short.
      #
      # The sweep itself is what runs: `Gate.:expire`'s AshOban trigger,
      # the production path, rather than a direct transition.
      # Check 4 is about a decision meeting a gate the *sweep* closed.
      with {:ok, gate} <- open_gate_of(run_id),
           {:ok, _gate} <- backdate(gate) do
        %{failure: 0} = AshOban.Test.schedule_and_run_triggers({Lagrange.Engine.Gate, :expire})
        :ok
      end
    end

    defp open_gate_of(run_id) do
      case Engine.open_gate_for_run(run_id, authorize?: false) do
        {:ok, nil} -> {:error, {:no_gate_open, run_id}}
        {:ok, gate} -> {:ok, gate}
        other -> other
      end
    end

    defp backdate(gate) do
      gate
      |> Ecto.Changeset.change(expires_at: DateTime.add(DateTime.utc_now(), -60, :second))
      |> AshPostgres.DataLayer.Info.repo(Lagrange.Engine.Gate, :mutate).update()
    end

    defp ensure_stage(run) do
      case Engine.list_stages_for_run(run.id, authorize?: false) do
        {:ok, [stage | _rest]} ->
          {:ok, stage}

        _none ->
          Engine.begin_stage(
            %{run_id: run.id, role: run.starting_stage, attempt: 1, input: %{}},
            authorize?: false
          )
      end
    end
  end
end
