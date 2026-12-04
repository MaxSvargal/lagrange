defmodule Mix.Tasks.Gatehouse.HandbackTest do
  @moduledoc """
  `mix gatehouse.handback` ends a lane (`testing/FR-1034`): it refuses
  uncommitted work, merges the base into a throwaway worktree of the lane's
  head, runs the whole-tree checks there and records the verdict under the
  merged tree's hash. The fixture is a mix project without dependencies, a
  `main` base and a `lane` worktree; the checks compile the merged tree.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1034, and the report every hand-back writes (coding-loop/FR-153)

  alias Gatehouse.{Handback, LaneReport, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @checks ["mix", "compile", "--warnings-as-errors", "--force"]
  @gate_slot Path.expand("../../../priv/mix/gate_slot.exs", __DIR__)

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(Path.join(main, "lib"))

    File.write!(Path.join(main, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0", deps: []]
    end
    """)

    File.write!(Path.join(main, ".gitignore"), "_build/\ndeps\n")
    File.write!(Path.join(main, "lib/a.ex"), a_source(["gone", "kept"]))
    git!(main, ["init", "-q", "-b", "main"])
    git!(main, ["config", "user.name", "t"])
    git!(main, ["config", "user.email", "t@t"])
    record!(main, "base")

    lane = Path.join(dir, "lane")
    git!(main, ["worktree", "add", "-q", "-b", "lane", lane])

    {:ok, main: main, lane: lane, dir: dir}
  end

  defp a_source(functions) do
    "defmodule A do\n" <>
      Enum.map_join(functions, "", &"  def #{&1}, do: :#{&1}\n") <>
      "end\n"
  end

  defp record!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-qm", message])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp snapshot(dir) do
    files =
      for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
          not String.contains?(path, "/_build/"),
          File.regular?(path),
          do: {Path.relative_to(path, dir), File.read!(path)}

    {git!(dir, ["rev-parse", "HEAD"]), git!(dir, ["status", "--porcelain"]), Enum.sort(files)}
  end

  defp worktrees(main), do: main |> git!(["worktree", "list"]) |> String.split("\n")

  @tag scenario: "testing/FR-1034/S1"
  test "testing/FR-1034/S1 uncommitted work is refused, naming it, and nothing is merged", ctx do
    File.write!(Path.join(ctx.lane, "lib/a.ex"), a_source(["gone", "kept", "more"]))
    File.write!(Path.join(ctx.lane, "lib/new.ex"), "defmodule New, do: nil\n")

    assert {:error, message} = Handback.run(ctx.lane, command: @checks)
    assert message =~ "lib/a.ex"
    assert message =~ "lib/new.ex"
    assert length(worktrees(ctx.main)) == 2
    assert Verdicts.all(ctx.lane) == []
  end

  @tag scenario: "testing/FR-1034/S2"
  test "testing/FR-1034/S2 a break only the merge shows fails, naming the compile error", ctx do
    File.write!(Path.join(ctx.lane, "lib/b.ex"), "defmodule B do\n  def b, do: A.gone()\nend\n")
    record!(ctx.lane, "call gone")
    File.write!(Path.join(ctx.main, "lib/a.ex"), a_source(["kept"]))
    record!(ctx.main, "remove gone")

    # Each side compiles alone.
    for side <- [ctx.lane, ctx.main] do
      assert {_, 0} = System.cmd(hd(@checks), tl(@checks), cd: side, stderr_to_stdout: true)
    end

    before = snapshot(ctx.lane)

    assert {:error, message} = Handback.run(ctx.lane, command: @checks)
    assert message =~ "A.gone/0"
    assert snapshot(ctx.lane) == before
    assert length(worktrees(ctx.main)) == 2

    assert [%{"gate" => "handback", "status" => "failed"}] = Verdicts.all(ctx.lane)
  end

  @tag scenario: "testing/FR-1034/S3"
  test "testing/FR-1034/S3 a clean merge passes and records the verdict under the merged tree",
       ctx do
    File.write!(Path.join(ctx.lane, "lib/b.ex"), "defmodule B do\n  def b, do: A.kept()\nend\n")
    record!(ctx.lane, "call kept")
    File.write!(Path.join(ctx.main, "lib/c.ex"), "defmodule C, do: nil\n")
    record!(ctx.main, "add c")

    assert {:ok, verdict} = Handback.run(ctx.lane, command: @checks)

    # The tree a real merge of the two heads writes.
    probe = Path.join(ctx.dir, "probe")
    git!(ctx.main, ["worktree", "add", "-q", "--detach", probe, "lane"])
    git!(probe, ["merge", "-q", "--no-edit", "main"])
    merged = git!(probe, ["rev-parse", "HEAD^{tree}"])
    git!(ctx.main, ["worktree", "remove", "--force", probe])

    assert verdict["tree"] == merged
    assert Verdicts.fetch(ctx.lane, merged, "handback")["status"] == "ok"
    assert length(worktrees(ctx.main)) == 2
  end

  @tag scenario: "testing/FR-009/S4"
  test "testing/FR-009/S4 the hand-back repeats only the packages whose tests the lane changed",
       ctx do
    File.write!(
      Path.join(ctx.main, ".gatehouse.exs"),
      "[package_surface: [packages: \"packages/*\"]]\n"
    )

    for package <- ["gatehouse", "lagrange_loop"] do
      File.mkdir_p!(Path.join(ctx.main, "packages/#{package}/test"))
      File.write!(Path.join(ctx.main, "packages/#{package}/mix.exs"), "")
      File.write!(Path.join(ctx.main, "packages/#{package}/test/a_test.exs"), "")
    end

    record!(ctx.main, "packages")
    git!(ctx.lane, ["merge", "-q", "main"])
    File.write!(Path.join(ctx.lane, "packages/gatehouse/test/a_test.exs"), "# changed\n")
    record!(ctx.lane, "change a gatehouse test")
    File.write!(Path.join(ctx.main, "packages/lagrange_loop/mix.exs"), "# base\n")
    record!(ctx.main, "base moves lagrange_loop")

    test = self()

    repeat = fn _dir, dirs, _base ->
      send(test, {:repeated, dirs})
      :ok
    end

    assert {:ok, verdict} = Handback.run(ctx.lane, command: @checks, repeat: repeat)
    assert_received {:repeated, ["packages/gatehouse"]}

    failing = fn _dir, _dirs, _base ->
      {:error, "package_repeat failed:\n  packages/gatehouse: seed 7"}
    end

    assert {:error, message} = Handback.run(ctx.lane, command: @checks, repeat: failing)
    assert message =~ "packages/gatehouse: seed 7"

    assert %{"failed" => [%{"step" => "package_repeat"}]} =
             Verdicts.fetch(ctx.lane, verdict["tree"], "handback")
  end

  @tag scenario: "testing/FR-1251/S2"
  test "testing/FR-1251/S2 a base flake of the repeat is a base finding and the verdict stays ok",
       ctx do
    File.write!(
      Path.join(ctx.main, ".gatehouse.exs"),
      "[package_surface: [packages: \"packages/*\"]]\n"
    )

    File.mkdir_p!(Path.join(ctx.main, "packages/gatehouse/test"))
    File.write!(Path.join(ctx.main, "packages/gatehouse/mix.exs"), "")
    File.write!(Path.join(ctx.main, "packages/gatehouse/test/a_test.exs"), "")
    record!(ctx.main, "packages")
    git!(ctx.lane, ["merge", "-q", "main"])
    File.write!(Path.join(ctx.lane, "packages/gatehouse/test/a_test.exs"), "# changed\n")
    record!(ctx.lane, "change a gatehouse test")

    flake = %{
      dir: "packages/gatehouse",
      test: "test x (XTest)",
      seed: 7,
      base: "abc123",
      file: "test/x_test.exs",
      runs: 1,
      failed: 1
    }

    repeat = fn _dir, _dirs, _base -> {:ok, [flake]} end

    assert {:ok, %{"status" => "ok", "failed" => []}} =
             Handback.run(ctx.lane, command: @checks, repeat: repeat)

    assert [%{"kind" => "base-finding", "text" => text}] = LaneReport.read(ctx.lane)["notes"]
    assert text =~ "test x (XTest)"
    assert text =~ "--seed 7"
    assert text =~ "base abc123"
  end

  test "a dependency's files resolve through the build's relative links", ctx do
    # Mix links a dependency's `include/` from `_build` with a path relative
    # to the build, into `deps/`, which the throwaway worktree lacks.
    File.mkdir_p!(Path.join(ctx.lane, "deps/x/include"))
    File.write!(Path.join(ctx.lane, "deps/x/include/x.hrl"), "-define(X, 1).\n")
    File.mkdir_p!(Path.join(ctx.lane, "_build/dev/lib/x"))

    File.ln_s!(
      "../../../../deps/x/include",
      Path.join(ctx.lane, "_build/dev/lib/x/include")
    )

    assert {:ok, _verdict} =
             Handback.run(ctx.lane, command: ["test", "-f", "_build/dev/lib/x/include/x.hrl"])
  end

  @tag scenario: "testing/FR-1175/S1"
  test "testing/FR-1175/S1 a link that leaves the lane through a linked deps/ resolves", ctx do
    shared = Path.join(ctx.dir, "shared/deps")
    File.mkdir_p!(Path.join(shared, "x/include"))
    File.write!(Path.join(shared, "x/include/x.hrl"), "-define(X, 1).\n")
    File.ln_s!(shared, Path.join(ctx.lane, "deps"))
    File.mkdir_p!(Path.join(ctx.lane, "_build/dev/lib/x"))
    File.mkdir_p!(Path.join(ctx.lane, "_build/dev/lib/fixture"))

    # Mix writes the link through the real path of the linked `deps/`.
    File.ln_s!(
      "../../../../../shared/deps/x/include",
      Path.join(ctx.lane, "_build/dev/lib/x/include")
    )

    # A path dependency's link stays on the merged tree's `priv/`.
    File.ln_s!("../../../../priv", Path.join(ctx.lane, "_build/dev/lib/fixture/priv"))
    File.mkdir_p!(Path.join(ctx.lane, "priv"))
    File.write!(Path.join(ctx.lane, "priv/lane.txt"), "lane\n")
    record!(ctx.lane, "add lane priv")
    File.mkdir_p!(Path.join(ctx.main, "priv"))
    File.write!(Path.join(ctx.main, "priv/base.txt"), "base\n")
    record!(ctx.main, "add priv")

    checks =
      "test -f _build/dev/lib/x/include/x.hrl && test -f _build/dev/lib/fixture/priv/base.txt"

    assert {:ok, _verdict} = Handback.run(ctx.lane, command: ["sh", "-c", checks])
  end

  @tag scenario: "testing/FR-1175/S3"
  test "testing/FR-1175/S3 a check that reads the tree's own deps/ finds the lane's", ctx do
    File.mkdir_p!(Path.join(ctx.lane, "deps/x"))
    File.write!(Path.join(ctx.lane, "deps/x/mix.exs"), "")

    assert {:ok, _verdict} =
             Handback.run(ctx.lane, command: ["sh", "-c", "test -f deps/x/mix.exs"])
  end

  test "the tree's deps/ is a real directory, which Mix needs to find hex deps locked", ctx do
    shared = Path.join(ctx.dir, "shared/deps")
    File.mkdir_p!(Path.join(shared, "x"))
    File.write!(Path.join(shared, "x/mix.exs"), "")
    File.ln_s!(shared, Path.join(ctx.lane, "deps"))

    checks = "test -d deps && test ! -L deps && test -f deps/x/mix.exs"
    assert {:ok, _verdict} = Handback.run(ctx.lane, command: ["sh", "-c", checks])
  end

  # The base gains a path dependency the lane takes, so a compile of the
  # merged tree builds `dep` once and, on a build kept at its path, never again.
  defp with_path_dep!(ctx) do
    File.mkdir_p!(Path.join(ctx.main, "packages/dep/lib"))

    File.write!(Path.join(ctx.main, "packages/dep/mix.exs"), """
    defmodule Dep.MixProject do
      use Mix.Project
      def project, do: [app: :dep, version: "0.1.0", deps: []]
    end
    """)

    File.write!(Path.join(ctx.main, "packages/dep/lib/dep.ex"), "defmodule Dep, do: nil\n")

    File.write!(Path.join(ctx.main, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0", deps: [{:dep, path: "packages/dep"}]]
    end
    """)

    File.write!(Path.join(ctx.main, ".gitignore"), "_build/\ndeps\n/packages/*/_build/\n")
    record!(ctx.main, "add a path dependency")
    git!(ctx.lane, ["merge", "-q", "--ff-only", "main"])
  end

  # A real `mix compile` in the trial tree, reporting its directory and output.
  defp compile(test, gate \\ nil) do
    fn [command | args], dir, env ->
      if gate, do: gate.(dir)
      result = System.cmd(command, args, cd: dir, env: env, stderr_to_stdout: true)
      send(test, {:compiled, dir, elem(result, 0)})
      result
    end
  end

  defp compiled do
    receive do
      {:compiled, dir, out} -> {dir, out}
    after
      0 -> flunk("the checks did not run")
    end
  end

  test "a second hand-back on an unchanged lock compiles no dependency", ctx do
    with_path_dep!(ctx)

    assert {:ok, _} = Handback.run(ctx.lane, command: ["mix", "compile"], cmd: compile(self()))
    {first, out} = compiled()
    assert out =~ "Generated dep app"
    assert length(worktrees(ctx.main)) == 2

    assert {:ok, _} = Handback.run(ctx.lane, command: ["mix", "compile"], cmd: compile(self()))
    {second, out} = compiled()
    refute out =~ "Compiling"
    refute out =~ "Generated dep app"
    assert second == first
    assert length(worktrees(ctx.main)) == 2
    assert git!(ctx.lane, ["status", "--porcelain", "--untracked-files=all"]) == ""
  end

  test "two hand-backs of one lane at once each pass and keep one build", ctx do
    with_path_dep!(ctx)
    test = self()

    # Each run holds its checks until both are inside them.
    gate = fn dir ->
      send(test, {:inside, dir, self()})

      receive do
        :go -> :ok
      after
        60_000 -> raise "the other hand-back never reached its checks"
      end
    end

    runs =
      for _ <- 1..2 do
        Task.async(fn ->
          Handback.run(ctx.lane, command: ["mix", "compile"], cmd: compile(test, gate))
        end)
      end

    inside =
      for _ <- 1..2 do
        assert_receive {:inside, dir, pid}, 60_000
        {dir, pid}
      end

    for {_dir, pid} <- inside, do: send(pid, :go)
    assert [{:ok, _}, {:ok, _}] = Task.await_many(runs, 120_000)

    [{one, _}, {other, _}] = inside
    assert one != other
    assert length(worktrees(ctx.main)) == 2
    assert git!(ctx.lane, ["status", "--porcelain", "--untracked-files=all"]) == ""

    _ = compiled()
    _ = compiled()

    assert {:ok, _} = Handback.run(ctx.lane, command: ["mix", "compile"], cmd: compile(self()))
    {_, out} = compiled()
    refute out =~ "Compiling"
  end

  test "the task's entry raises on a refusal and prints a pass", ctx do
    File.write!(Path.join(ctx.lane, "lib/a.ex"), a_source(["kept"]))

    assert_raise Mix.Error, ~r/lib\/a\.ex/, fn ->
      Handback.main(["--base", "main"], ctx.lane, command: @checks)
    end

    git!(ctx.lane, ["checkout", "--", "lib/a.ex"])
    assert :ok = Handback.main([], ctx.lane, command: @checks)
    assert_received {:mix_shell, :info, ["hand-back: no loop host" <> _]}
    assert_received {:mix_shell, :info, ["hand-back: ok" <> _]}
  end

  @tag scenario: "coding-loop/FR-153/S3"
  test "coding-loop/FR-153/S3 a failed trial merge writes the head, failed and the finding to the report",
       ctx do
    File.write!(Path.join(ctx.lane, "lib/b.ex"), "defmodule B, do: nil\n")
    record!(ctx.lane, "add b")
    head = git!(ctx.lane, ["rev-parse", "HEAD"])
    stamped = %{"head" => "an older head", "items" => [%{"id" => "1.1"}]}
    {:ok, _} = LaneReport.write(ctx.lane, %{"tasks" => stamped, "ids" => stamped})
    {:ok, _} = LaneReport.note(ctx.lane, "decision", "kept the base")
    failing = ["sh", "-c", "echo 'error: widget check is red'; exit 1"]

    assert {:error, _message} = Handback.run(ctx.lane, command: failing)

    report = LaneReport.read(ctx.lane)
    assert report["head"] == head
    assert %{"status" => "failed", "finding" => finding} = report["handback"]
    assert finding =~ "error: widget check is red"
    assert report["tasks"] == stamped
    assert report["ids"] == stamped
    assert [%{"kind" => "decision"}] = report["notes"]

    assert [%{"gate" => "handback", "status" => "failed", "finding" => verdict}] =
             report["verdicts"]

    assert verdict =~ "widget check is red"
  end

  test "a check whose child outlives it ends the hand-back when the check exits", ctx do
    orphan = Path.join(ctx.dir, "orphan.pid")
    on_exit(fn -> kill(orphan, "-KILL") end)
    left = ["sh", "-c", "sleep 300 & echo $! > #{orphan}; echo 'error: the check is red'; exit 1"]

    task = Task.async(fn -> Handback.run(ctx.lane, command: left) end)

    assert {:ok, {:error, message}} =
             Task.yield(task, 20_000) || Task.shutdown(task, :brutal_kill)

    assert message =~ "error: the check is red"
    assert %{"status" => "failed"} = LaneReport.read(ctx.lane)["handback"]
  end

  test "a hand-back stopped by SIGTERM under its gate slot exits 143 and reports the stop",
       ctx do
    check = Path.join(ctx.dir, "check.pid")
    started = Path.join(ctx.dir, "check.started")
    {_, 0} = System.cmd("mkfifo", [started])
    on_exit(fn -> kill(check, "-KILL") end)
    sleeper = ["sh", "-c", "echo $$ > #{check}; echo started > #{started}; exec sleep 300"]

    reader =
      Port.open({:spawn_executable, System.find_executable("cat")}, [:binary, args: [started]])

    # A `cat` whose FIFO no writer opened blocks in its open, and closing its
    # port never ends it: the exit kills it.
    {:os_pid, cat} = Port.info(reader, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-KILL", to_string(cat)], stderr_to_stdout: true) end)

    paths =
      for path <- :code.get_path(),
          String.contains?(to_string(path), "/_build/"),
          do: ["-pa", to_string(path)]

    script = """
    Application.ensure_all_started(:mix)
    Code.require_file(#{inspect(@gate_slot)})

    Gatehouse.GateSlot.hold(
      "mix gatehouse.handback",
      fn -> Gatehouse.Handback.main([], #{inspect(ctx.lane)}, command: #{inspect(sleeper)}) end,
      heavy: true
    )
    """

    env = [
      {~c"GATEHOUSE_HEAVY_PORT", ~c"#{Gatehouse.Ports.free_block(1) + 100}"},
      {~c"GATEHOUSE_GATE_SLOTS", ~c"1"},
      {~c"XDG_STATE_HOME", to_charlist(ctx.dir)},
      {~c"TMPDIR", to_charlist(ctx.dir)},
      {~c"GATEHOUSE_GATE_SLOT", false},
      {~c"GATEHOUSE_HEAVY_RUN", false}
    ]

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        env: env,
        args: List.flatten(paths) ++ ["-e", script]
      ])

    {:os_pid, beam} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-KILL", to_string(beam)], stderr_to_stdout: true) end)
    assert_receive {^reader, {:data, "started\n"}}, 30_000

    System.cmd("kill", ["-TERM", to_string(beam)])

    assert_receive {^port, {:exit_status, 143}}, 20_000
    assert %{"status" => "crashed", "finding" => finding} = LaneReport.read(ctx.lane)["handback"]
    assert finding =~ "SIGTERM"
  end

  defp kill(pidfile, signal) do
    with {:ok, text} <- File.read(pidfile),
         {pid, ""} when pid > 1 <- Integer.parse(String.trim(text)),
         do: System.cmd("kill", [signal, Integer.to_string(pid)], stderr_to_stdout: true)
  end

  test "a refused hand-back writes the refusal and a passing one its pass", ctx do
    File.write!(Path.join(ctx.lane, "lib/new.ex"), "defmodule New, do: nil\n")

    assert {:error, _} = Handback.run(ctx.lane, command: @checks)
    assert %{"status" => "refused", "finding" => refusal} = LaneReport.read(ctx.lane)["handback"]
    assert refusal =~ "lib/new.ex"
    assert LaneReport.read(ctx.lane)["paths"]["untracked"] == ["lib/new.ex"]

    record!(ctx.lane, "add new")
    assert {:ok, _} = Handback.run(ctx.lane, command: @checks)
    assert %{"status" => "ok", "finding" => nil} = LaneReport.read(ctx.lane)["handback"]
  end

  # protects: testing/FR-1295 - the trial merge has the lane's node_modules

  # The lane tracks `assets/package.json`; git ignores `node_modules`.
  defp assets!(lane) do
    File.mkdir_p!(Path.join(lane, "assets"))
    File.write!(Path.join(lane, "assets/package.json"), "{}\n")
    File.write!(Path.join(lane, ".gitignore"), "_build/\ndeps\nnode_modules\n")
    record!(lane, "track assets")
  end

  @tag scenario: "testing/FR-1295/S1"
  test "testing/FR-1295/S1 the trial worktree gets the lane's node_modules", ctx do
    assets!(ctx.lane)
    module = Path.join(ctx.lane, "assets/node_modules/x/index.js")
    File.mkdir_p!(Path.dirname(module))
    File.write!(module, "lane\n")

    # The check reads the module, then writes into it, as a build would.
    check = [
      "sh",
      "-c",
      "test -f assets/node_modules/x/index.js && echo trial > assets/node_modules/x/index.js"
    ]

    assert {:ok, verdict} = Handback.run(ctx.lane, command: check)
    assert verdict["status"] == "ok"
    assert File.read!(module) == "lane\n"
  end

  @tag scenario: "testing/FR-1295/S2"
  test "testing/FR-1295/S2 a lane without node_modules is told so up front", ctx do
    assets!(ctx.lane)
    head = git!(ctx.lane, ["rev-parse", "HEAD"])
    test = self()

    cmd = fn argv, _dir, _env ->
      send(test, {:ran, argv})
      {"", 0}
    end

    assert {:error, message} = Handback.run(ctx.lane, command: @checks, cmd: cmd)
    assert message =~ "assets"
    assert message =~ "mix gatehouse.lane.new"
    refute_received {:ran, _}
    assert git!(ctx.lane, ["rev-parse", "HEAD"]) == head
    assert length(worktrees(ctx.main)) == 2
    assert Verdicts.all(ctx.lane) == []
  end

  @tag scenario: "testing/FR-1295/S3"
  test "testing/FR-1295/S3 a checkout with no package.json is unaffected", ctx do
    File.write!(Path.join(ctx.lane, "lib/b.ex"), "defmodule B do\n  def b, do: A.kept()\nend\n")
    record!(ctx.lane, "call kept")

    check = ["sh", "-c", "test -z \"$(find . -name node_modules -not -path './_build/*')\""]

    assert {:ok, verdict} = Handback.run(ctx.lane, command: check)
    assert Verdicts.fetch(ctx.lane, verdict["tree"], "handback")["status"] == "ok"
    assert length(worktrees(ctx.main)) == 2
  end
end
