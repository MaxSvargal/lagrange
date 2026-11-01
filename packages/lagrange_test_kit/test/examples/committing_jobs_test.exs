defmodule KitTest.Examples.CommittingJobsTest do
  # Sync: shared_sandbox -- commits past the sandbox, so a reader across tenants sees its rows
  use KitTest.DataCase, async: false

  @moduletag :committing

  setup_all do
    {:ok, left} = Agent.start(fn -> [] end)

    on_exit(fn ->
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(KitTest.Repo, sandbox: false)
      ids = Agent.get(left, & &1)
      assert [] == for(id <- ids, KitTest.Repo.get(Oban.Job, id), do: id)
    end)

    %{left: left}
  end

  test "a committing test's Oban job is gone once the test has ended", %{left: left} do
    name = make_ref()
    start_supervised!({Oban, name: name, repo: KitTest.Repo, testing: :manual})
    {:ok, job} = Oban.insert(name, Oban.Job.new(%{}, worker: "KitTest.Noop", queue: "default"))
    Agent.update(left, &[job.id | &1])
  end

  test "a committing test's Oban jobs are deleted when it ends, and no other test's" do
    name = make_ref()
    start_supervised!({Oban, name: name, repo: KitTest.Repo, testing: :manual})
    job = fn -> Oban.Job.new(%{}, worker: "KitTest.Noop", queue: "default") end

    {:ok, own} = Oban.insert(name, job.())
    {:ok, by_task} = Task.async(fn -> Oban.insert(name, job.()) end) |> Task.await()
    {:ok, others} = spawn_insert(name, job.())

    LagrangeTestKit.Database.delete_jobs!(KitTest.Repo)

    refute KitTest.Repo.get(Oban.Job, own.id)
    refute KitTest.Repo.get(Oban.Job, by_task.id)
    assert KitTest.Repo.get(Oban.Job, others.id)
    KitTest.Repo.delete!(%Oban.Job{id: others.id})
  end

  defp spawn_insert(name, changeset) do
    test = self()

    spawn(fn ->
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(KitTest.Repo, sandbox: false)
      send(test, {:inserted, Oban.insert(name, changeset)})
    end)

    assert_receive {:inserted, inserted}
    inserted
  end
end
