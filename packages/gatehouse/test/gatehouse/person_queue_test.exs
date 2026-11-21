defmodule Gatehouse.PersonQueueTest do
  # protects: coding-loop/FR-686, a runbook enters the person queue's approved/ only through an
  # approval by an actor other than agent or runner, with a marker holding its digest
  # guards: Gatehouse.Person.Queue, Mix.Tasks.Gatehouse.Person
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.Person.Queue
  alias Mix.Tasks.Gatehouse.Person

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    queue = Path.join(dir, "queue")
    env(%{"LAGRANGE_PERSON_QUEUE" => queue, "GATEHOUSE_ACTOR" => nil})
    %{queue: queue}
  end

  defp env(vars), do: Config.put_scoped(:env, Map.merge(Config.override(:env) || %{}, vars))

  defp runbook(dir, name, lines) do
    path = Path.join(dir, name)
    File.write!(path, Enum.join(lines, "\n") <> "\n")
    path
  end

  # The task's exit status and what it said.
  defp person(args) do
    me = self()

    capture_io(fn ->
      status =
        try do
          Person.run(args)
          0
        catch
          :exit, {:shutdown, status} -> status
        end

      send(me, {:status, status})
    end)

    assert_received {:status, status}
    {status, said()}
  end

  defp said do
    receive do
      {:mix_shell, _kind, [line]} -> line <> "\n" <> said()
    after
      0 -> ""
    end
  end

  describe "coding-loop/FR-686/S1" do
    @describetag scenario: "coding-loop/FR-686/S1"

    test "an agent cannot approve", %{tmp_dir: dir, queue: queue} do
      {0, _} = person(["queue", "add", runbook(dir, "fix", ["check true"])])

      for actor <- ["agent", "runner"] do
        env(%{"GATEHOUSE_ACTOR" => actor})
        {status, said} = person(["queue", "approve", "fix"])

        assert status != 0
        assert said =~ "may not approve", said
      end

      assert File.ls!(Path.join(queue, "pending")) == ["fix"]
      assert Path.wildcard(Path.join(queue, "approved/*")) == []
    end
  end

  describe "coding-loop/FR-686/S2" do
    @describetag scenario: "coding-loop/FR-686/S2"

    test "the orchestrator approves", %{tmp_dir: dir, queue: queue} do
      path = runbook(dir, "fix", ["check true"])
      {0, _} = person(["queue", "add", path])
      env(%{"GATEHOUSE_ACTOR" => "orchestrator"})

      {0, said} = person(["queue", "approve", "fix"])

      item = Path.join(queue, "approved/000001-fix")
      assert said =~ item, said
      assert File.read!(item) == File.read!(path)
      assert File.ls!(Path.join(queue, "pending")) == []

      marker = File.read!(item <> ".approved")
      assert marker =~ "sha256: #{Queue.digest(path)}\n", marker
      assert marker =~ "by: orchestrator\n", marker
      assert marker =~ ~r/^at: \d{4}-\d\d-\d\dT/m, marker

      {0, _} = person(["queue", "add", runbook(dir, "next", ["check true"])])
      {0, _} = person(["queue", "approve", "next"])
      assert File.exists?(Path.join(queue, "approved/000002-next.approved"))

      {0, said} = person(["queue", "status"])
      assert said =~ "approved/000001-fix: approved", said
      assert said =~ "approved/000002-next: approved", said
    end
  end
end
