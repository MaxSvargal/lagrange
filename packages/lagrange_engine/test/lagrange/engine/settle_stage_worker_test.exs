defmodule Lagrange.Engine.SettleStageWorkerTest do
  @moduledoc """
  A stage that ended after its start job returned is settled by a settle job
  (`agents/FR-243`), and it gets the handling the start job would have given the same answer:

  - an error with tries left restarts the same stage, the tries counted, so
    `FR-081`'s bound is the stage's and not each job's;
  - an error on the last try ends the run `:attempts_exhausted`;
  - a cancel ends it `:unexpected_fault`, unless the cancel is a parked run's;
  - a snooze restarts the same stage later, spending no try;
  - an ok does nothing.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]
  import Lagrange.Engine.Test.SharedHelpers, only: [reload: 1, start_jobs: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Workers.StageWorker
  alias Lagrange.Engine.Test.Generators

  for tries <- 1..3 do
    @tag subject:
           "Lagrange.Engine.Workers.StageWorker/error-try-#{tries}-3-#{if tries < 3 do
             "restarts the stage"
           else
             "ends the run"
           end}"
    test "an error on try #{tries} of 3 #{if tries < 3, do: "restarts the stage", else: "ends the run"}" do
      run = running_run()
      tries = unquote(tries)

      assert :ok = settle(run, %{"outcome" => "error", "reason" => ":boom"}, tries)

      if tries < 3 do
        assert reload(run).state == :running
        assert [job] = start_jobs(run)
        assert job.args["attempt"] == 2
        assert job.args["tries"] == tries
        assert job.args["generation"] == "t#{tries}"
        assert job.args["input"] == %{"objective" => "plan"}
      else
        assert %{state: :failed, terminal_cause: :attempts_exhausted} = reload(run)
        assert start_jobs(run) == []
      end
    end
  end

  @tag subject: "Lagrange.Engine.Workers.StageWorker/cancel-ends-run-fault"
  test "a cancel ends the run as a fault" do
    run = running_run()
    assert :ok = settle(run, %{"outcome" => "cancel", "reason" => ":nope", "quiet" => false}, 1)
    assert %{state: :failed, terminal_cause: :unexpected_fault} = reload(run)
  end

  @tag subject: "Lagrange.Engine.Workers.StageWorker/parked-run-s-cancel-ends"
  test "a parked run's cancel ends nothing" do
    run = running_run()
    assert :ok = settle(run, %{"outcome" => "cancel", "reason" => ":paused", "quiet" => true}, 1)
    assert reload(run).state == :running
    assert start_jobs(run) == []
  end

  @tag subject: "Lagrange.Engine.Workers.StageWorker/snooze-restarts-stage-later-spends"
  test "a snooze restarts the stage later and spends no try" do
    run = running_run()
    assert :ok = settle(run, %{"outcome" => "snooze", "seconds" => 30}, 2)
    assert [job] = start_jobs(run)
    assert job.state == "scheduled"
    assert job.args["tries"] == 1
    assert job.args["generation"] == "z7"
  end

  @tag subject: "Lagrange.Engine.Workers.StageWorker/ok-does-nothing"
  test "an ok does nothing" do
    run = running_run()
    assert :ok = settle(run, %{"outcome" => "ok"}, 1)
    assert reload(run).state == :running
    assert start_jobs(run) == []
  end

  defp settle(run, summary, tries) do
    start = %{
      "role" => "shout",
      "attempt" => 2,
      "input" => %{"objective" => "plan"},
      "tries" => tries,
      "max_attempts" => 3
    }

    args = %{"run_id" => run.id, "start" => start, "summary" => summary}
    StageWorker.settle(args, %Oban.Job{id: 7, args: args})
  end

  defp running_run do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: "settle-#{uid()}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid()}"}, scope: scope)

    %{
      tenant_id: tenant.id,
      thread_id: thread.id,
      project_id: project.id,
      starting_stage: :shout,
      instruction: "a settings screen",
      scope_snapshot: %{"tenant_id" => tenant.id}
    }
    |> Engine.admit_run!(scope: scope)
    |> Engine.start_run!(%{current_stage: :shout}, scope: scope)
  end

  defp uid, do: System.unique_integer([:positive])
end
