defmodule Lagrange.Engine.Test.Flows.ProbeDomain do
  @moduledoc "Test-only domain hosting `Lagrange.Engine.Test.Flows.Probe` (`agents/FR-467`)."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Engine.Test.Flows.Probe)
  end
end

defmodule Lagrange.Engine.Test.Flows.Probe do
  @moduledoc "An action an action step runs: it answers with the tenant it ran in (`agents/FR-467`)."
  use Ash.Resource, domain: Lagrange.Engine.Test.Flows.ProbeDomain

  actions do
    action :whoami, :map do
      run(fn _input, context -> {:ok, %{"tenant" => tenant_id(context.tenant)}} end)
    end
  end

  defp tenant_id(%{id: id}), do: id
  defp tenant_id(id), do: id
end

defmodule Lagrange.Engine.Test.Flows.Trace do
  @moduledoc "Reports a fixture flow's body running to the test (`agents/FR-461`)."

  @doc "Emits `[:lagrange, :test, :flow_body]` naming the step and what it saw."
  @spec hit(atom(), term()) :: :ok
  def hit(step, data),
    do: :telemetry.execute([:lagrange, :test, :flow_body], %{count: 1}, %{step: step, data: data})
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Items do
  @moduledoc "The fan-out's item list (`agents/FR-462`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :run)
    {:ok, %{"items" => state["input"]["items"]}}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Double do
  @moduledoc "One map child: doubles its item (`agents/FR-462`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, state["item"])
    {:ok, %{"value" => state["item"] * 2}}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Sum do
  @moduledoc "The fan-out's join (`agents/FR-462`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    values = Enum.map(state["each"], & &1["value"])
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, values)
    {:ok, %{"total" => Enum.sum(values)}}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Mark do
  @moduledoc "A step that names itself, and undoes itself (`agents/FR-463`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :run)
    {:ok, %{"step" => to_string(context.step)}}
  end

  @impl true
  def compensate(_result, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :compensate)
    :ok
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Fail do
  @moduledoc "A step that fails for good (`agents/FR-463`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :run)
    {:error, "c refused"}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Stuck do
  @moduledoc "A step whose undo always refuses (`agents/FR-463`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :run)
    {:ok, %{"step" => to_string(context.step)}}
  end

  @impl true
  def compensate(_result, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :compensate)
    {:error, "cannot undo"}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Proof do
  @moduledoc "The wait's condition: proven once enough time has passed (`agents/FR-464`)."

  @doc "Holds once `input[\"proven_after_ms\"]` has passed since the wait began."
  @spec proven?(map(), Lagrange.Engine.Flow.Context.t()) :: boolean()
  def proven?(state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, context.now)

    case state["input"]["proven_after_ms"] do
      after_ms when is_integer(after_ms) ->
        after_ms <= DateTime.diff(context.now, context.started_at, :millisecond)

      _never ->
        false
    end
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Echo do
  @moduledoc "Returns the signal its wait took (`agents/FR-465`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, state["answered"])
    {:ok, %{"got" => state["answered"]}}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Flaky do
  @moduledoc "Fails its first attempt and succeeds after (`agents/FR-466`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, state["side"])

    if context.attempt == 1, do: {:retry, "first attempt"}, else: {:ok, %{"ok" => true}}
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Size do
  @moduledoc "The branch's arm (`agents/FR-468`)."

  @doc "Holds when the input's `n` is above five."
  @spec large?(map(), Lagrange.Engine.Flow.Context.t()) :: boolean()
  def large?(state, _context), do: state["input"]["n"] > 5
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Done do
  @moduledoc "The child flow's result (`agents/FR-468`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :run)
    {:ok, %{"from_child" => true}}
  end
end

defmodule Lagrange.Engine.Test.Flows.Fanout do
  @moduledoc "A pure step, a map over its items, a join (`agents/FR-462`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_fanout)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:items,
      run: B.Items,
      pure: true,
      label: "Gathering the items",
      description: "Reads the list of items the run was given."
    )

    map :each do
      over({:items, "items"})
      label("Working through each item")
      description("Takes the items one at a time, two at once at most.")
      max_concurrency(2)

      step(:double,
        run: B.Double,
        label: "Doubling",
        description: "Doubles the one item it was handed."
      )
    end

    step(:sum,
      run: B.Sum,
      label: "Adding up",
      description: "Adds the doubled items into one total."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Saga do
  @moduledoc "Two compensable steps, then one that fails for good (`agents/FR-463`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_saga)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:a,
      run: B.Mark,
      compensate: B.Mark,
      label: "First change",
      description: "A first change the run can undo.",
      shared?: true
    )

    step(:b,
      run: B.Mark,
      compensate: B.Mark,
      label: "Second change",
      description: "A second change, made after the first.",
      shared?: true
    )

    step(:c,
      run: B.Fail,
      compensate: B.Mark,
      attempts: 1,
      label: "Third change",
      description: "A third change, which fails for good.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.StuckSaga do
  @moduledoc "A saga whose middle step cannot be undone (`agents/FR-463`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_stuck_saga)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:a,
      run: B.Mark,
      compensate: B.Mark,
      label: "First change",
      description: "A first change the run can undo.",
      shared?: true
    )

    step(:b,
      run: B.Stuck,
      compensate: B.Stuck,
      attempts: 2,
      label: "Second change",
      description: "A second change, made after the first.",
      shared?: true
    )

    step(:c,
      run: B.Fail,
      attempts: 1,
      label: "Third change",
      description: "A third change, which fails for good.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Waits do
  @moduledoc "A wait checked each minute with a three-minute deadline (`agents/FR-464`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_wait)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    wait(:proven,
      until: {B.Proof, :proven?},
      every: 60_000,
      deadline: 180_000,
      on_deadline: :expire,
      label: "Waiting for proof",
      description: "Checks each minute whether enough time has passed, for three minutes."
    )

    step(:promote,
      run: B.Mark,
      next: :complete,
      label: "Promoting",
      description: "Goes ahead once the wait was proven in time."
    )

    step(:expire,
      run: B.Mark,
      label: "Giving up",
      description: "Runs instead when the wait reached its deadline unproven."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Signals do
  @moduledoc "A wait for a signal between two steps (`agents/FR-465`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_signal)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:before,
      run: B.Mark,
      label: "Getting ready",
      description: "The step before the run waits for an answer."
    )

    wait(:answered,
      on: {:signal, :answered},
      label: "Waiting for an answer",
      description: "Holds the run until someone sends the answer it needs."
    )

    step(:use,
      run: B.Echo,
      label: "Using the answer",
      description: "Hands back the answer the wait received."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Approval do
  @moduledoc "A step, then a wait for `:approved`, then a step (`engine/FR-574`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_approval)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:approval_draft,
      run: B.Mark,
      label: "Drafting for approval",
      description: "The step before the run waits for approval."
    )

    wait(:await_approval,
      on: {:signal, :approved},
      label: "Waiting for approval",
      description: "Holds the run until someone approves it."
    )

    step(:approval_release,
      run: B.Echo,
      label: "Publishing",
      description: "Hands back what the approval carried."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Checkpoint do
  @moduledoc "A recorded step, then one that retries once (`agents/FR-466`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_checkpoint)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:side,
      run: B.Mark,
      label: "Recording a side effect",
      description: "A recorded step whose result a retry must not repeat."
    )

    step(:flaky,
      run: B.Flaky,
      label: "Trying again",
      description: "Fails its first attempt and succeeds on the next."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.PureChain do
  @moduledoc "Three pure steps whose last retries once (`agents/FR-466`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_pure_chain)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:p1,
      run: B.Mark,
      pure: true,
      label: "First quick step",
      description: "The first of three steps that run in one go."
    )

    step(:p2,
      run: B.Mark,
      pure: true,
      label: "Second quick step",
      description: "The second of three steps that run in one go."
    )

    step(:p3,
      run: B.Flaky,
      pure: true,
      label: "Last quick step",
      description: "The last of three quick steps; it fails once, then succeeds."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.PureFive do
  @moduledoc "Five pure steps (`agents/FR-469`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_pure_five)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:s1,
      run: B.Mark,
      pure: true,
      label: "First of five",
      description: "The first of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s2,
      run: B.Mark,
      pure: true,
      label: "Second of five",
      description: "The second of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s3,
      run: B.Mark,
      pure: true,
      label: "Third of five",
      description: "The third of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s4,
      run: B.Mark,
      pure: true,
      label: "Fourth of five",
      description: "The fourth of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s5,
      run: B.Mark,
      pure: true,
      label: "Fifth of five",
      description: "The fifth of five steps that each do the same small thing.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.PlainFive do
  @moduledoc "Five recorded steps (`agents/FR-469`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_plain_five)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:s1,
      run: B.Mark,
      label: "First of five",
      description: "The first of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s2,
      run: B.Mark,
      label: "Second of five",
      description: "The second of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s3,
      run: B.Mark,
      label: "Third of five",
      description: "The third of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s4,
      run: B.Mark,
      label: "Fourth of five",
      description: "The fourth of five steps that each do the same small thing.",
      shared?: true
    )

    step(:s5,
      run: B.Mark,
      label: "Fifth of five",
      description: "The fifth of five steps that each do the same small thing.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Act do
  @moduledoc "One action step (`agents/FR-467`)."
  use Lagrange.Engine.Flow

  pipeline_name(:flow_act)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:whoami,
      executor: {:action, Lagrange.Engine.Test.Flows.Probe, :whoami},
      label: "Checking the account",
      description: "Answers with the account the step ran in."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Branches do
  @moduledoc "A branch on the input's size (`agents/FR-468`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_branch)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    branch(:size,
      when: [large: {B.Size, :large?}],
      else: :small,
      label: "Sizing up",
      description: "Sends a large input one way and anything else the other."
    )

    step(:large,
      run: B.Mark,
      next: :complete,
      label: "Handling a large input",
      description: "The path a large input takes."
    )

    step(:small,
      run: B.Mark,
      label: "Handling a small input",
      description: "The path any input that is not large takes."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Child do
  @moduledoc "A child flow that waits for a release (`agents/FR-468`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_child)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    wait(:release,
      on: {:signal, :release},
      label: "Waiting to be released",
      description: "Holds the child run until it is told to go on."
    )

    step(:done,
      run: B.Done,
      label: "Finishing the child",
      description: "Hands the child run's result back to its parent."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Parent do
  @moduledoc "A parent whose child is cancelled with it (`agents/FR-468`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_parent)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    flow(:child, Lagrange.Engine.Test.Flows.Child,
      parent: :cancel,
      label: "Running the child",
      description: "Starts a child run and waits for it to finish.",
      shared?: true
    )

    step(:after_child,
      run: B.Mark,
      label: "After the child",
      description: "The step the parent runs once its child is done.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.DetachedParent do
  @moduledoc "A parent whose child outlives it (`agents/FR-468`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_detached_parent)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    flow(:child, Lagrange.Engine.Test.Flows.Child,
      parent: :detach,
      label: "Running the child",
      description: "Starts a child run and waits for it to finish.",
      shared?: true
    )

    step(:after_child,
      run: B.Mark,
      label: "After the child",
      description: "The step the parent runs once its child is done.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Drift do
  @moduledoc "A step whose result breaks its own invariant (`verification/FR-005`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, _context), do: {:ok, %{"n" => -1}}

  @doc "Holds when the count step's `n` is not negative."
  @spec non_negative?(map(), Lagrange.Engine.Flow.Context.t()) :: boolean()
  def non_negative?(state, _context), do: state["count"]["n"] >= 0
end

defmodule Lagrange.Engine.Test.Flows.Drifting do
  @moduledoc "A step that breaks its invariant, then one more (`verification/FR-005`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_drifting)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  roles do
    role(:count,
      label: "Counting",
      description: "Counts what the run was given; the count is never negative.",
      shared?: true,
      not_implemented: "a flow step runs the body its flow declares"
    )

    role(:after,
      label: "Finishing up",
      description: "The step after the count, which shows the run went on.",
      shared?: true,
      not_implemented: "a flow step runs the body its flow declares"
    )
  end

  flow do
    step(:count, run: B.Drift, invariant: {B.Drift, :non_negative?})
    step(:after, run: B.Mark)
  end
end

defmodule Lagrange.Engine.Test.Flows.Observed do
  @moduledoc "A flow declaring objectives on its run and one step (`observability/FR-005`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_observed)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:fetch,
      run: B.Mark,
      label: "Fetching",
      description: "The one step whose own speed is watched."
    )
  end

  observability do
    slo(p95: 2_000, success: 0.99)
    slo(:fetch, p95: 500)
  end
end

defmodule Lagrange.Engine.Test.Flows.Queued do
  @moduledoc "A step on the stage worker's queue, then one on its own (`agents/FR-494`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_queued)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:prepare,
      run: B.Mark,
      label: "Preparing",
      description: "Prepares the command."
    )

    step(:command,
      run: B.Mark,
      queue: :commands,
      label: "Running the command",
      description: "Runs the command on its own queue."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Versions.V1 do
  @moduledoc "Version 1 of a flow that changes under its runs (`agents/FR-543`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_versions)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:outline,
      run: B.Mark,
      label: "Outlining",
      description: "Outlines the instruction without calling a model."
    )

    wait(:review,
      on: {:signal, :reviewed},
      label: "Waiting for review",
      description: "Holds the run until a reviewer signals."
    )

    step(:enrich,
      run: B.Mark,
      label: "Enriching",
      description: "Adds detail to the draft without calling a model."
    )

    step(:publish,
      run: B.Mark,
      label: "Publishing the draft",
      description: "Marks the draft published without calling a model."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Versions.Renamed do
  @moduledoc "Version 2: `review` is `approve` (`agents/FR-543/S1`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_versions)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:outline,
      run: B.Mark,
      label: "Outlining",
      description: "Outlines the instruction without calling a model."
    )

    wait(:approve,
      on: {:signal, :reviewed},
      was: [:review],
      label: "Waiting for approval",
      description: "Holds the run until an approver signals."
    )

    step(:enrich,
      run: B.Mark,
      label: "Enriching",
      description: "Adds detail to the draft without calling a model."
    )

    step(:publish,
      run: B.Mark,
      label: "Publishing the draft",
      description: "Marks the draft published without calling a model."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Versions.Retired do
  @moduledoc "Version 3: `enrich` is retired into the last step (`agents/FR-543/S2`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_versions)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:outline,
      run: B.Mark,
      label: "Outlining",
      description: "Outlines the instruction without calling a model."
    )

    wait(:approve,
      on: {:signal, :reviewed},
      was: [:review],
      label: "Waiting for approval",
      description: "Holds the run until an approver signals."
    )

    step(:publish,
      run: B.Mark,
      label: "Publishing the draft",
      description: "Marks the draft published without calling a model."
    )

    retire(:enrich, resume_at: :publish)
  end
end

defmodule Lagrange.Engine.Test.Flows.Versions.Dropped do
  @moduledoc "Version 3 without a declaration for `enrich` (`agents/FR-543/S3`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_versions)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:outline,
      run: B.Mark,
      label: "Outlining",
      description: "Outlines the instruction without calling a model."
    )

    wait(:approve,
      on: {:signal, :reviewed},
      was: [:review],
      label: "Waiting for approval",
      description: "Holds the run until an approver signals."
    )

    step(:publish,
      run: B.Mark,
      label: "Publishing the draft",
      description: "Marks the draft published without calling a model."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Revised do
  @moduledoc "Hands back the revision its wait took (`engine/FR-607`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, _context), do: {:ok, %{"revised" => state["detached_revised"]}}
end

defmodule Lagrange.Engine.Test.Flows.Bodies.Joined do
  @moduledoc "Hands back what the join read of the detached child (`engine/FR-607`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, _context), do: {:ok, %{"read" => state["build"]}}
end

defmodule Lagrange.Engine.Test.Flows.DetachedWork do
  @moduledoc "A child that drafts, waits for a revision, then finishes (`engine/FR-607`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_detached_work)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:detached_draft,
      run: B.Mark,
      label: "Drafting the backend",
      description: "The child's first result, recorded before it waits."
    )

    wait(:detached_revised,
      on: {:signal, :plan_revised},
      label: "Waiting for a revised plan",
      description: "Holds the child until the plan is revised."
    )

    step(:detached_done,
      run: B.Revised,
      label: "Finishing the backend",
      description: "Hands back the revision the child took."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.DetachedFailing do
  @moduledoc "A child that fails at once (`engine/FR-607`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_detached_failing)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:detached_boom,
      run: B.Fail,
      label: "Failing the backend",
      description: "A child step that fails for good."
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.Joining do
  @moduledoc "A parent that starts a detached child, asks, then joins it (`engine/FR-607`)."
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_joining)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    flow(:build, Lagrange.Engine.Test.Flows.DetachedWork,
      detached: true,
      joins_at: :join,
      forwards: [:plan_revised],
      label: "Building the backend",
      description: "Starts the child and goes on without waiting.",
      shared?: true
    )

    step(:design,
      run: B.Mark,
      ask: :step_review,
      label: "Designing",
      description: "Runs while the child builds, and asks for a review.",
      shared?: true
    )

    step(:join,
      run: B.Joined,
      label: "Joining the backend",
      description: "Reads what the child came to.",
      shared?: true
    )
  end
end

defmodule Lagrange.Engine.Test.Flows.JoiningFailed do
  @moduledoc "A parent whose detached child fails (`engine/FR-607`)."
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_joining_failed)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    flow(:build, Lagrange.Engine.Test.Flows.DetachedFailing,
      detached: true,
      joins_at: :join,
      forwards: [:plan_revised],
      label: "Building the backend",
      description: "Starts the child and goes on without waiting.",
      shared?: true
    )

    step(:design,
      run: B.Mark,
      ask: :step_review,
      label: "Designing",
      description: "Runs while the child builds, and asks for a review.",
      shared?: true
    )

    step(:join,
      run: B.Joined,
      label: "Joining the backend",
      description: "Reads what the child came to.",
      shared?: true
    )
  end
end
