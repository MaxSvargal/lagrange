defmodule Lagrange.Engine.GateRacesTest do
  @moduledoc "One winner on each guarded `Lagrange.Engine.Gate` transition, and on an expiry against a decision (`testing/FR-038`)."
  use Lagrange.Engine.Test.Case, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  use Lagrange.Resource.Test.Transitions,
    resource: Lagrange.Engine.Gate,
    callers: 8,
    seed: {__MODULE__, :seed},
    inputs: %{decide: %{decision: %{"action" => "approve"}}, reject: %{disposition: :retry}}

  alias Lagrange.Engine
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Test.Generators

  race(:expire, :decide, one_winner: true, run: {Lagrange.Engine.Test.EchoPipeline, "race it"})

  @doc "An open gate on a run of its own tenant."
  def seed(Lagrange.Engine.Gate, state: :open) do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "gate-race")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "race"}, scope: scope)

    run =
      %{
        tenant_id: tenant.id,
        thread_id: thread.id,
        project_id: project.id,
        route: :echo,
        instruction: "race",
        scope_snapshot: %{"tenant_id" => tenant.id}
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(%{run_id: run.id, role: :shout, attempt: 1, input: %{}}, scope: scope)

    {:ok, gate} = Gates.open(stage, :echo_ack, scope: scope)
    gate
  end
end
