defmodule Axonn.Promoted.PlatformFaultsDoNotSpendTheRun.HarnessCredentialWaitTest do
  @moduledoc """
  Promoted out of the archived change platform-faults-do-not-spend-the-run.

  `model-access/FR-038` -- an admitted run waits for a harness that has a
  credential: it does not begin a stage and is not settled as failed.
  """
  # Sync: node_global -- the driver swaps the launcher node-wide
  use Axonn.Engine.Test.DataCase, async: false

  import Axonn.TestKit.Context, only: [scope_for: 1]

  alias Axonn.Engine
  alias Axonn.Engine.Roles.Model
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Workers.StageWorker
  alias Axonn.ModelAccess.Backend

  defmodule SwitchedDriver do
    @moduledoc false
    @behaviour Axonn.ModelAccess.Cli.Driver

    def credentialed(value), do: :persistent_term.put({__MODULE__, :credentialed}, value)

    @impl true
    def availability do
      if :persistent_term.get({__MODULE__, :credentialed}),
        do: Backend.available(Axonn.ModelAccess.Cli),
        else: Backend.unavailable(Axonn.ModelAccess.Cli, :unauthenticated, "no credential")
    end

    @impl true
    def invoke(_prompt, _paths, _opts) do
      send(:persistent_term.get({__MODULE__, :test}), :invoked)
      {:ok, %{text: "{}", events: []}}
    end
  end

  setup do
    :ok = Axonn.Engine.Test.bind(Axonn.Engine.Harness, Axonn.ModelAccess.EngineHarness)
    :persistent_term.put({SwitchedDriver, :test}, self())
    SwitchedDriver.credentialed(false)

    previous = Axonn.Config.get_env(:axonn_engine, Model, [])

    with_config(:axonn_engine, [{Model, Keyword.put(previous, :delegated_driver, SwitchedDriver)}])

    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "credential-wait")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "wait"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: "a site for my roastery",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    {:ok, scope: scope, run: run}
  end

  @tag scenario: "model-access/FR-038/S1"
  test "a run waits while the harness has no credential", ctx do
    assert {:ok, _job} = StageWorker.enqueue(ctx.run, :shout, %{})

    assert %{snoozed: 1, failure: 0, discard: 0} = Oban.drain_queue(queue: :stages)

    refute_received :invoked
    assert Engine.list_stages_for_run!(ctx.run.id, scope: ctx.scope) == []

    run = Engine.get_run!(ctx.run.id, scope: ctx.scope)
    assert run.state == :admitted
    refute run.holds_tenant_slot?
  end

  @tag scenario: "model-access/FR-038/S2"
  test "the run starts when the credential is there", ctx do
    assert {:ok, _job} = StageWorker.enqueue(ctx.run, :shout, %{})

    assert %{snoozed: 1} = Oban.drain_queue(queue: :stages)

    SwitchedDriver.credentialed(true)
    Oban.drain_queue(queue: :stages, with_scheduled: true)

    assert [%{role: :shout}] = Engine.list_stages_for_run!(ctx.run.id, scope: ctx.scope)
    refute Engine.get_run!(ctx.run.id, scope: ctx.scope).state == :admitted
  end
end
