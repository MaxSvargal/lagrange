defmodule Gatehouse.PersonQueueTest do
  # protects: coding-loop/FR-686, a runbook enters the person queue's approved/ only through an
  # approval by an actor other than agent or runner, with a marker holding its digest
  # protects: coding-loop/FR-687, one runner at a time runs each approved item once, in order,
  # and refuses one without a matching marker
  # guards: Gatehouse.Person.Queue, Mix.Tasks.Gatehouse.Person
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.Person.Queue
  alias Mix.Tasks.Gatehouse.Person

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    queue = Path.join(dir, "queue")

    env(%{
      "LAGRANGE_PERSON_QUEUE" => queue,
      "LAGRANGE_PERSON_QUEUE_PORT" => Integer.to_string(free_port()),
      "GATEHOUSE_ACTOR" => nil
    })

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

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    port
  end

  # Adds and approves, as the orchestrator, a runbook of one `check`.
  defp approved(dir, name, check) do
    {0, _} = person(["queue", "add", runbook(dir, name, [check])])
    env(%{"GATEHOUSE_ACTOR" => "orchestrator"})
    {0, _} = person(["queue", "approve", name])
    env(%{"GATEHOUSE_ACTOR" => nil})
  end

  describe "coding-loop/FR-687/S1" do
    @describetag scenario: "coding-loop/FR-687/S1"

    test "an unapproved or changed item does not run", %{tmp_dir: dir, queue: queue} do
      approved(dir, "changed", ~s(check touch "#{dir}/changed.ran"))

      File.write!(
        Path.join(queue, "approved/000001-changed"),
        ~s(check touch "#{dir}/edited.ran"\n)
      )

      File.write!(
        Path.join(queue, "approved/000002-bare"),
        ~s(check touch "#{dir}/bare.ran"\n)
      )

      {0, said} = person(["queue", "run"])

      assert said =~ "refused 000001-changed: changed after approval", said
      assert said =~ "refused 000002-bare: no approval marker", said

      assert File.read!(Path.join(queue, "refused/000001-changed/reason")) =~
               "changed after approval"

      assert File.read!(Path.join(queue, "refused/000002-bare/reason")) =~ "no approval marker"
      assert File.ls!(Path.join(queue, "approved")) == []

      for ran <- ~w(changed.ran edited.ran bare.ran),
          do: refute(File.exists?(Path.join(dir, ran)), ran)
    end
  end

  describe "coding-loop/FR-687/S2" do
    @describetag scenario: "coding-loop/FR-687/S2"

    test "items run in order, once", %{tmp_dir: dir, queue: queue} do
      names = Path.join(dir, "names")

      for name <- ~w(first second),
          do: approved(dir, name, ~s(check sh -c "echo #{name} >> '#{names}'; echo said #{name}"))

      {0, _} = person(["queue", "run"])
      {0, _} = person(["queue", "run"])

      assert File.read!(names) == "first\nsecond\n"

      for {name, seq} <- [{"first", "000001"}, {"second", "000002"}] do
        item = Path.join(queue, "done/#{seq}-#{name}")
        assert Queue.read(Path.join(item, "state")) == "ok"
        assert Queue.read(Path.join(item, "exit")) == "0"
        assert File.read!(Path.join(item, "output.log")) =~ "said #{name}"
        assert File.exists?(Path.join(item, "started")) and File.exists?(Path.join(item, "ended"))
      end
    end

    test "an item a crash left running is marked lost and not run again", %{
      tmp_dir: dir,
      queue: queue
    } do
      item = Path.join(queue, "done/000001-crashed")
      File.mkdir_p!(item)
      File.write!(Path.join(item, "runbook"), ~s(check touch "#{dir}/again.ran"\n))
      File.write!(Path.join(item, "state"), "running\n")

      {0, said} = person(["queue", "run"])

      assert said =~ "000001-crashed was left running; marked lost", said
      assert Queue.read(Path.join(item, "state")) == "lost"
      refute File.exists?(Path.join(dir, "again.ran"))
    end
  end

  describe "coding-loop/FR-687/S3" do
    @describetag scenario: "coding-loop/FR-687/S3"

    test "a second runner does not run", %{tmp_dir: dir, queue: queue} do
      {:ok, lock} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
      {:ok, port} = :inet.port(lock)
      env(%{"LAGRANGE_PERSON_QUEUE_PORT" => Integer.to_string(port)})
      approved(dir, "waits", ~s(check touch "#{dir}/waits.ran"))

      {0, said} = person(["queue", "run"])
      :gen_tcp.close(lock)

      assert said =~ "person queue: another runner holds it", said
      assert File.exists?(Path.join(queue, "approved/000001-waits"))
      refute File.exists?(Path.join(dir, "waits.ran"))
    end
  end

  describe "queue install" do
    setup %{tmp_dir: dir} do
      {:ok, calls} = Agent.start_link(fn -> [] end)
      home = Path.join(dir, "home")
      repo = Path.join(dir, "repo")
      File.mkdir_p!(repo)
      Gatehouse.GitFixture.repo!(repo, %{"a.txt" => "a\n"})

      launchctl = fn args ->
        Agent.update(calls, &[args | &1])
        if match?(["print" | _], args), do: {"", 113}, else: {"", 0}
      end

      Config.put_scoped(:seat, home: home, mix: "/opt/mix", uid: 501, launchctl: launchctl)
      Config.put_scoped(:root, repo)
      %{calls: calls, home: home, repo: repo}
    end

    test "--print prints the agent that runs the queue on a change of approved/", %{
      queue: queue,
      repo: repo,
      home: home
    } do
      {0, plist} = person(["queue", "install", "--print"])

      assert plist =~ "<key>WatchPaths</key>\n  <array>\n    <string>#{queue}/approved</string>",
             plist

      assert plist =~ "<key>StartInterval</key><integer>60</integer>", plist

      assert plist =~
               "<string>/opt/mix</string>\n    <string>gatehouse.person</string>\n    <string>queue</string>\n    <string>run</string>",
             plist

      assert plist =~ "<key>WorkingDirectory</key><string>#{repo}</string>", plist
      refute File.exists?(Path.join(home, "Library"))
    end

    test "install writes the plist and loads it through launchctl", %{calls: calls, home: home} do
      {0, said} = person(["queue", "install"])

      file = Path.join(home, "Library/LaunchAgents/dev.lagrange.person-queue.plist")
      assert said =~ "installed dev.lagrange.person-queue", said
      assert File.read!(file) =~ "<string>gatehouse.person</string>"
      assert ["bootstrap", "gui/501", file] in Agent.get(calls, & &1)
    end
  end
end
