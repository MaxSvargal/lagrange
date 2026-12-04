defmodule Lagrange.Hosting.Publish.StoreSeededTest do
  @moduledoc "`Phases.store_seeded/1`: a publish seeds the store it migrated."
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Publish.Phases
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism

  @stack :store_seeded

  setup do
    Mechanism.install(:healthy, stack: @stack)
    {:ok, run: %{record: record(), slot: "b", deployment: %{id: "d-1"}}}
  end

  @tag subject: "Lagrange.Hosting.Publish.Phases/publish-runs-seed-script-in-slot"
  test "a publish runs the application's seed script in its slot", ctx do
    test = self()

    Mechanism.on_execute(fn {"sh", ["-c", script]} ->
      send(test, {:script, script})
      nil
    end)

    assert :ok = Phases.store_seeded(ctx.run)
    assert_received {:script, script}
    assert script =~ "if [ -f priv/repo/seeds.exs ]; then mix run priv/repo/seeds.exs; fi"
    assert script =~ "/workspace/.slots/b"
  end

  @tag subject: "Lagrange.Hosting.Publish.Phases/seed-that-fails-leaves-publish-going"
  test "a seed that fails is logged and leaves the publish going", ctx do
    Mechanism.on_execute(fn _command -> %{exit_status: 1, stderr: "seed refused"} end)

    log = capture_log(fn -> assert :ok = Phases.store_seeded(ctx.run) end)
    assert log =~ "deployment d-1 serves an unseeded store"
    assert log =~ "seed refused"
  end

  defp record do
    project =
      Ash.create!(Project, %{owner_ref: Ash.UUID.generate(), name: "seeded"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "live",
          target_stack: :elixir,
          template_name: "elixir",
          purpose: :production
        },
        action: :create,
        authorize?: false
      )

    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: environment.id,
          mechanism: @stack
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :running)
    record
  end
end
