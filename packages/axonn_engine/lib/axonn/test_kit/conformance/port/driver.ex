if Mix.env() == :test do
  defmodule Axonn.Engine.Port.Conformance.Driver do
    @moduledoc """
    How the conformance suite makes events happen.

    The suite checks the port's **join** -- ordering, deduplication, isolation and
    the exactly-one-terminal guarantee -- and to check any of those it has to
    cause events. Each adapter causes them differently, so causing them is the
    one thing the suite cannot do for itself.

    ## ⚠️ Why this is not the suite testing an easier operation than the real one

    The first failure mode in `docs/explanation/verify-what-a-check-measures.md`
    is a probe that exercises something easier than the real thing and reads green. It is worth saying
    plainly why driving emission directly is not an instance of it.

    What the suite is checking is the *seam*: given that a run emits, does a
    subscriber see each event exactly once, in order, and nothing of anyone
    else's. That property is independent of what produced the event, and a suite
    that ran a whole pipeline per check would be measuring the pipeline -- so a
    Planner regression would fail the port's isolation check, and a broken join
    would be indistinguishable from a broken role.

    The live driver also does not take a shortcut *within* its own side: it emits
    through `Axonn.Engine.emit_run_event/2`, which is the same action a role
    calls, allocating `seq` under the same lock and fanning out on the same bus.
    What a real run adds on top of that is a reason for the event, and reasons are
    what `Axonn.Build.Roles.PlannerTest` covers end to end.
    """
    @moduledoc tier: :internal

    @doc """
    Sets up whatever this adapter needs and returns the suite's context.

    Must return a map with at least `:scope` and `:thread_id`. It runs inside the
    consumer's own `setup`, so it may register `on_exit` callbacks.
    """
    @callback setup_conformance() :: map()

    @doc """
    Records one event on a run, and delivers it unless `deliver: false`.

    Returns the `seq` it was given. `deliver: false` is what the out-of-order and
    late-arrival checks are built from -- see `Axonn.Engine.Port.Fake` on why
    recording and delivering are separate operations in both adapters.
    """
    @callback emit(run_id :: String.t(), kind :: atom(), payload :: map(), opts :: keyword()) ::
                {:ok, pos_integer()} | {:error, term()}

    @doc "Delivers an already-recorded event again, or for the first time."
    @callback replay(run_id :: String.t(), seq :: pos_integer()) :: :ok | {:error, term()}

    @doc """
    Drives the run to a terminal state by a route other than cancellation.

    Separate from `Axonn.Engine.Port.AgentRuns.cancel_run/2` on purpose: check 2
    needs a run that ended *without* anyone cancelling it, or it would only ever
    be checking the cancel path.
    """
    @callback terminate(run_id :: String.t(), cause :: atom()) :: :ok | {:error, term()}

    @doc """
    Opens a decision gate on a run.

    ⚠️ Only reached by an adapter that implements `supply_decision/3`. Check 4
    probes for the refusal first, so a driver whose adapter reports the operation
    unimplemented may raise here rather than pretend -- and should, because a
    driver that quietly did nothing would turn an unimplemented operation into a
    passing check.
    """
    @callback open_gate(run_id :: String.t(), awaited :: map()) :: :ok | {:error, term()}

    @doc "Expires an open gate. Same reachability note as `c:open_gate/2`."
    @callback expire_gate(run_id :: String.t()) :: :ok | {:error, term()}
  end
end
