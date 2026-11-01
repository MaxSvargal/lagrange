defmodule Lagrange.Promoted.ResumeSuspendedJobsAndCheckQueues.StepQueueBootTest do
  @moduledoc """
  Promoted out of the archived change resume-suspended-jobs-and-check-queues.

  `agents/FR-494/S2` -- a step queue the job config lacks fails the boot.
  """
  # Sync: app_env -- sets the engine's pipeline registry, which every layer publish reads.
  use ExUnit.Case, async: false

  defmodule Mark do
    @moduledoc false
    @behaviour Lagrange.Engine.Flow.Step

    @impl true
    def run(_state, _context), do: {:ok, %{}}
  end

  defmodule Nowhere do
    @moduledoc false
    use Lagrange.Engine.Flow

    pipeline_name(:flow_nowhere)
    conversation(false)
    capacity(holds_tenant_slot?: false)

    flow do
      step(:prepare, run: Mark, label: "Preparing", description: "Runs on the stage queue.")

      step(:command,
        run: Mark,
        queue: :nowhere,
        label: "Running",
        description: "Names a queue no Oban runs."
      )
    end
  end

  defmodule Registry do
    @moduledoc false
    use Lagrange.Engine.Registry, default: Nowhere, pipelines: [Nowhere], retired: []
  end

  setup do
    previous = Lagrange.Engine.Config.put(:pipelines, Registry)
    on_exit(fn -> Lagrange.Engine.Config.put(:pipelines, previous) end)
  end

  @tag subject: "Lagrange.Platform.Application/a-flow-step-on-a-missing-queue-fails-the-boot"
  test "a product whose flow step names a queue its Oban lacks does not boot" do
    error =
      assert_raise ArgumentError, fn ->
        Lagrange.Platform.Application.children(Lagrange.Platform.TestRepo, [],
          oban: [queues: [stages: 1]]
        )
      end

    assert error.message =~ inspect(Nowhere)
    assert error.message =~ ":command"
    assert error.message =~ ":nowhere"
    refute error.message =~ ":prepare"

    assert is_list(
             Lagrange.Platform.Application.children(Lagrange.Platform.TestRepo, [],
               oban: [queues: [stages: 1, nowhere: 1]]
             )
           )
  end

  @tag subject: "Lagrange.Platform.Application/an-unloaded-registry-boots-with-no-flows"
  test "a product whose configured registry is not loaded boots with no flows to check" do
    Lagrange.Engine.Config.put(:pipelines, Lagrange.ModelAccess.NoSuchRegistry)

    assert is_list(
             Lagrange.Platform.Application.children(Lagrange.Platform.TestRepo, [],
               oban: [queues: [stages: 1]]
             )
           )
  end
end
