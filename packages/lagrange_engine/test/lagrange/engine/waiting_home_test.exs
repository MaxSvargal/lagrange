# guards: agents/FR-325, the waiting lines never take the planner's agent home
defmodule Lagrange.Engine.WaitingHomeTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Waiting
  alias Lagrange.Storage.Filesystem

  @tag subject: "Lagrange.Engine.Waiting/waiting-call-runs-home-own"
  test "the waiting call runs in a home of its own, beside the stage's" do
    attribution = %{
      tenant_ref: Ecto.UUID.generate(),
      run_ref: Ecto.UUID.generate(),
      environment_ref: :none
    }

    {:ok, stage_home} = Filesystem.run_path(attribution)
    {:ok, %{storage_path: waiting_home}} = Waiting.launch_paths(attribution)

    refute waiting_home == stage_home
    refute String.starts_with?(stage_home, waiting_home)
  end
end
