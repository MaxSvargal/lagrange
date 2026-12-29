defmodule Lagrange.Hosting.ServeProvenWhileMergingTest do
  @moduledoc """
  `sandbox/FR-1593`, `sandbox/FR-1594`: a start inside an open merge runs the
  proven commit in slot `"a"`, and the site facts say so.
  """
  use Lagrange.Platform.DataCase, async: true

  # guards: sandbox/FR-1593 -- a start is a sequence of sandbox commands and git worktrees, which no declaration holds

  import ExUnit.CaptureLog
  import Lagrange.Hosting.Test.ConflictedWorkspace

  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.Publish.Candidate
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Slots
  alias Lagrange.Hosting.StartRepair
  alias Lagrange.Hosting.Test.Generators
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Platform.TestSupport.Generators.Tenancy
  alias Lagrange.Storage.Filesystem

  defmodule Ports do
    @moduledoc false
    def address(_sandbox, _port), do: {:ok, Process.get(:slot_b)}
  end

  @stack :merge_open
  @service_port 4100

  setup do
    Mechanism.install(:healthy, stack: @stack)
    sandbox_answers(fn _script -> nil end)
    scope = Tenancy.new_scope()
    environment = Generators.environment(target_stack: @stack, scope: scope)

    {:ok, root} =
      Filesystem.workspace_path(%{
        tenant_ref: Ash.UUID.generate(),
        environment_ref: environment.id
      })

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    conflicted!(root)

    {:ok, scope: scope, environment: environment, root: root, record: running(environment, root)}
  end

  @tag scenario: "sandbox/FR-1593/S1"
  test "a restart inside an open merge runs the proven commit on the service port", ctx do
    proven = proven!(ctx)

    assert :ok = MaterializedApp.restart(ctx.record)

    assert started(scripts()) == ["a"]
    assert File.read!(Path.join(ctx.root, ".slots/a/page.txt")) == "base\n"
    assert git(Path.join(ctx.root, ".slots/a"), ["rev-parse", "HEAD"]) == proven
    assert Slots.standing(ctx.root) == proven
    assert Slots.serving(ctx.root) == :root

    assert File.read!(Path.join(ctx.root, "page.txt")) =~ "<<<<<<<"
    assert git(ctx.root, ["rev-parse", "--verify", "MERGE_HEAD"]) != ""
  end

  @tag scenario: "sandbox/FR-1593/S2"
  test "with no proven commit a start runs the workspace's last commit", ctx do
    assert :ok = MaterializedApp.start(ctx.record)

    assert started(scripts()) == ["a"]
    assert File.read!(Path.join(ctx.root, ".slots/a/page.txt")) == "main\n"
    assert Slots.standing(ctx.root) == git(ctx.root, ["rev-parse", "HEAD"])
  end

  @tag scenario: "sandbox/FR-1593/S4"
  test "a published slot is started as before, with nothing else checked out", ctx do
    proven!(ctx)
    :ok = Slots.serve(ctx.root, "b")

    assert :ok = MaterializedApp.start_from(ctx.record, {:running, 10})

    assert started(scripts()) == ["b"]
    refute File.exists?(Path.join(ctx.root, ".slots/a"))
    assert Slots.standing(ctx.root) == nil
  end

  @tag subject: "sandbox/FR-1593/a-failed-seed-starts-the-workspace"
  test "a version that cannot be prepared leaves the start to the workspace", ctx do
    proven!(ctx)
    sandbox_answers(fn script -> if script =~ "cp -a", do: seed_failure(script) end)

    log = capture_log(fn -> assert :ok = MaterializedApp.restart(ctx.record) end)

    assert log =~ "no version could stand in"
    assert started(scripts()) == [:root]
    assert Slots.standing(ctx.root) == nil
  end

  @tag scenario: "sandbox/FR-1593/S3"
  test "a restart after the merge is resolved stops the stand-in, then runs the workspace", ctx do
    proven!(ctx)
    :ok = MaterializedApp.restart(ctx.record)
    scripts()
    resolve!(ctx.root)

    assert :ok = MaterializedApp.restart(ctx.record)

    assert ran(scripts()) == [{:stop, "a"}, {:stop, :root}, {:start, :root}]
    assert Slots.standing(ctx.root) == nil
  end

  @tag subject: "sandbox/FR-1593/readers-ask-the-running-slot"
  test "a live stand-in reads as running, and as a restart once the merge is resolved", ctx do
    proven!(ctx)
    processes()
    :ok = MaterializedApp.restart(ctx.record)

    assert {:ok, {:running, 7}} = MaterializedApp.probe(ctx.record)
    scripts()
    MaterializedApp.log_tail(ctx.record, 5)
    MaterializedApp.building?(ctx.record)
    MaterializedApp.reading(ctx.record)
    assert [_, _, _] = logs = scripts()
    assert Enum.all?(logs, &(&1 =~ "-a.log"))
    assert :ok = MaterializedApp.ensure_started(ctx.record)
    assert ran(scripts()) == []

    resolve!(ctx.root)
    assert {:ok, :restart} = MaterializedApp.probe(ctx.record)
    assert :ok = MaterializedApp.ensure_started(ctx.record)
    assert ran(scripts()) == [{:stop, "a"}, {:stop, :root}, {:start, :root}]
    assert {:ok, {:running, 7}} = MaterializedApp.probe(ctx.record)
  end

  @tag subject: "sandbox/FR-1593/a-dead-stand-in-starts-again"
  test "a stand-in that exited is started again while the merge is held", ctx do
    proven!(ctx)
    :ok = MaterializedApp.restart(ctx.record)
    scripts()

    assert :ok = MaterializedApp.start_from(ctx.record, :start)

    assert started(scripts()) == ["a"]
  end

  @tag subject: "sandbox/FR-1593/a-first-publish-ends-the-stand-in"
  test "a first publish that adopts the root into slot b ends the stand-in", ctx do
    proven!(ctx)
    :ok = MaterializedApp.restart(ctx.record)
    scripts()
    record = %{ctx.record | address: answering()}
    Process.put(:slot_b, answering())

    assert {:ok, "b"} = Candidate.adopt(Ports, record, ctx.root)

    assert ran(scripts()) == [{:stop, "b"}, {:start, "b"}, {:stop, "a"}, {:stop, :root}]
    assert Slots.serving(ctx.root) == "b"
    assert Slots.standing(ctx.root) == nil
  end

  @tag subject: "sandbox/FR-1593/a-candidate-in-the-slot-ends-the-stand-in"
  test "a publish into the stand-in's slot is no longer a stand-in", ctx do
    proven!(ctx)
    :ok = MaterializedApp.restart(ctx.record)

    assert :ok = MaterializedApp.stop(ctx.record, "a")

    assert Slots.standing(ctx.root) == nil
  end

  @tag subject: "sandbox/FR-1593/a-failed-migration-is-read-from-the-stand-in"
  test "a migration that failed at the stand-in's start is read from its slot", ctx do
    proven!(ctx)
    deployment = Generators.deployment(environment: ctx.environment)

    for state <- [:building, :migrating, :applying, :smoking, :live], reduce: deployment do
      deployment ->
        Ash.update!(deployment, %{to: state}, action: :advance, authorize?: false)
    end

    :ok = MaterializedApp.restart(ctx.record)
    scripts()

    assert :ok = StartRepair.record_migration_failure(ctx.record)

    assert [script] = scripts()
    assert script =~ "cd /workspace/.slots/a "
  end

  @tag scenario: "sandbox/FR-1594/S1"
  test "the site facts name the proven commit and the conflicted file, for its members only",
       ctx do
    proven = proven!(ctx)
    :ok = MaterializedApp.restart(ctx.record)

    assert {:ok, %{open_merge: %{commit: ^proven, paths: ["page.txt"]}}} =
             Lagrange.Hosting.site_facts(ctx.scope, ctx.environment.id)

    assert {:error, :not_found} =
             Lagrange.Hosting.site_facts(Tenancy.new_scope(), ctx.environment.id)
  end

  @tag scenario: "sandbox/FR-1594/S2"
  test "the site facts name no open merge once the workspace runs again", ctx do
    proven!(ctx)
    :ok = MaterializedApp.restart(ctx.record)
    resolve!(ctx.root)
    :ok = MaterializedApp.restart(ctx.record)

    assert {:ok, %{open_merge: nil}} =
             Lagrange.Hosting.site_facts(ctx.scope, ctx.environment.id)
  end

  @tag subject: "sandbox/FR-1594/a-published-slot-names-no-merge"
  test "the site facts of a published slot name no open merge", ctx do
    proven!(ctx)
    :ok = Slots.serve(ctx.root, "b")

    assert {:ok, %{open_merge: nil}} =
             Lagrange.Hosting.site_facts(ctx.scope, ctx.environment.id)
  end

  @tag subject: "sandbox/FR-1594/open-pages-hear-of-it"
  test "a stand-in that starts or ends is told to the organization's open pages", ctx do
    proven!(ctx)
    environment_id = ctx.environment.id
    topic = Lagrange.Hosting.topic(ctx.record.owner_ref)
    :ok = Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), topic)

    :ok = MaterializedApp.restart(ctx.record)
    assert_receive {:site_status, ^environment_id}
    refute_received {:site_status, ^environment_id}

    resolve!(ctx.root)
    :ok = MaterializedApp.restart(ctx.record)
    assert_receive {:site_status, ^environment_id}
  end

  defp resolve!(root) do
    File.write!(Path.join(root, "page.txt"), "both\n")
  end

  # Answers a probe and a log read for the process each start left in its slot.
  defp processes do
    running = :ets.new(:running, [:public])

    sandbox_answers(fn script ->
      case step(script) do
        {:start, slot} -> :ets.insert(running, {slot}) && nil
        {:stop, slot} -> :ets.delete(running, slot) && nil
        :other -> read(running, script)
      end
    end)
  end

  defp read(running, script) do
    slot = if script =~ "/workspace/.slots/a ", do: "a", else: :root

    if script =~ "pgrep",
      do: %{stdout: if(:ets.member(running, slot), do: "leave-it 7\n", else: "start-it\n")}
  end

  defp answering do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(listen)

    start_supervised!({Task, fn -> answer(listen) end}, id: port)
    "127.0.0.1:#{port}"
  end

  defp answer(listen) do
    {:ok, socket} = :gen_tcp.accept(listen)
    {:ok, _request} = :gen_tcp.recv(socket, 0)
    :gen_tcp.send(socket, "HTTP/1.1 200 OK\r\ncontent-length: 0\r\nconnection: close\r\n\r\n")
    :gen_tcp.close(socket)
    answer(listen)
  end

  defp seed_failure("rm -rf " <> _seed), do: %{exit_status: 1, stderr: "no space left"}
  defp seed_failure(_start), do: nil

  defp proven!(ctx) do
    sha = git(ctx.root, ["rev-parse", "HEAD~1"])

    Ash.update!(ctx.environment, %{commit_sha: sha, tree_sha: "tree"},
      action: :record_proof,
      authorize?: false
    )

    sha
  end

  defp sandbox_answers(respond) do
    test = self()

    Mechanism.on_execute(fn {"sh", ["-c", script]} ->
      send(test, {:script, script})
      respond.(script)
    end)
  end

  defp scripts do
    receive do
      {:script, script} -> [script | scripts()]
    after
      0 -> []
    end
  end

  defp ran(scripts), do: scripts |> Enum.map(&step/1) |> Enum.reject(&(&1 == :other))
  defp started(scripts), do: for({:start, slot} <- ran(scripts), do: slot)

  defp step(script) do
    cond do
      script =~ "pkill -f '[p]hx.server'" -> {:stop, :root}
      script =~ ~r/pkill -f '\([a-z|]+\)-slot=\[a\]'/ -> {:stop, "a"}
      script =~ ~r/pkill -f '\([a-z|]+\)-slot=\[b\]'/ -> {:stop, "b"}
      script =~ "mix phx.server" -> {:start, :root}
      script =~ "lagrange-slot=a" and script =~ "export PORT=#{@service_port}\n" -> {:start, "a"}
      script =~ "lagrange-slot=b" -> {:start, "b"}
      true -> :other
    end
  end

  defp running(environment, root) do
    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: environment.owner_ref,
          environment_ref: environment.id,
          mechanism: @stack,
          workspace_path: root,
          service_port: @service_port
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :running)
    Ash.update!(record, %{address: "127.0.0.1:1"}, action: :mark_running, authorize?: false)
  end
end
