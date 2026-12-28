# protects: coding-loop/FR-310 a watch never goes on ticking on a build that is no longer the one on disk
defmodule Lagrange.Loop.CodeIdentityTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Build, CodeIdentity, Crashes, Git, NextBuild}
  alias Lagrange.Loop.Store.Loop

  @pin String.duplicate("1", 40)
  @lock """
  %{
    "lagrange": {:git, "https://example.com/lagrange.git", "#{@pin}", [ref: "#{@pin}"]},
  }
  """

  # A module of `dir`'s build, loaded from there at version 1.
  setup %{dir: dir} do
    {product, clone} =
      cloned!(dir, %{}, %{"mix.lock" => @lock, ".gitignore" => "/_build\n/deps\n"})

    module = Module.concat([CodeIdentityFixture, "Step#{System.unique_integer([:positive])}"])
    build!(clone, module, 1)
    ebin = String.to_charlist(ebin(clone))
    :code.add_patha(ebin)
    {:module, ^module} = :code.load_file(module)

    on_exit(fn ->
      :code.del_path(ebin)
      unload(module)
    end)

    {:ok, product: product, clone: clone, module: module}
  end

  defp ebin(root), do: Path.join(root, "_build/ebin")

  defp build!(root, module, version) do
    {:ok, ^module, beam} =
      :compile.forms([
        {:attribute, 1, :module, module},
        {:attribute, 1, :export, [run: 0]},
        {:function, 1, :run, 0, [{:clause, 1, [], [], [{:integer, 1, version}]}]}
      ])

    File.mkdir_p!(ebin(root))
    File.write!(Path.join(ebin(root), "#{module}.beam"), beam)
  end

  defp unload(module) do
    :code.purge(module)
    :code.delete(module)
    :code.purge(module)
  end

  defp stale(module), do: for({m, :modified} <- :code.module_status([module]), do: m)

  # `versions` in turn on disk, one for each check; ticks and checks go to the test.
  defp watched(clone, module, versions, opts \\ []) do
    {:ok, left} = Agent.start_link(fn -> versions end)
    test = self()

    check = fn ->
      version = Agent.get_and_update(left, &List.pop_at(&1, 0))
      version || flunk("the watch goes on past its last check")
      build!(clone, module, version)
      send(test, {:checked, version})
      stale(module)
    end

    tick = fn _ -> send(test, :ticked) end

    with_io(fn ->
      catch_exit(CodeIdentity.watch(clone, 1, tick, [stale: check, recheck: 1] ++ opts))
    end)
  end

  @tag scenario: "coding-loop/FR-310/S3"
  test "a watch started on an older build ticks until its build is made, then restarts on it",
       %{product: product, clone: clone, module: module} do
    NextBuild.stamp(clone)
    new = lands!(product, %{"packages/lagrange_loop/lib/x.ex" => "landed\n"})
    git!(clone, ["pull", "-q", "--ff-only"])
    assert NextBuild.behind?(clone)
    test = self()

    compile = fn ["compile"], dir ->
      send(test, {:compiled, Git.commit(dir, "HEAD")})
      build!(dir, module, 2)
      {"", 0}
    end

    opts = [pin: @pin, deps_get: fn _ -> :ok end, cmd: compile]

    ticks = fn _ ->
      assert NextBuild.behind?(clone), "a tick began on the old build with the new one on disk"
      tick(clone, opts)
      Process.sleep(25)
    end

    watch = fn tick ->
      CodeIdentity.watch(clone, 1, tick, stale: fn -> stale(module) end, recheck: 1)
    end

    {exit, out} = with_io(fn -> catch_exit(watch.(ticks)) end)
    assert exit == {:shutdown, 75}
    assert out =~ inspect(module)
    assert_received {:compiled, ^new}
    refute_received {:compiled, _}
    refute NextBuild.behind?(clone)

    # The watch that starts again has loaded the new build and ticks on it.
    unload(module)
    assert module.run() == 2

    again = fn _ ->
      send(self(), :stop)
      tick(clone, opts)
    end

    assert {:stop, ""} = with_io(fn -> watch.(again) end)
  end

  @tag scenario: "coding-loop/FR-310/S3"
  test "the second check that reads one new build exits 75 with one line and no tick",
       %{clone: clone, module: module} do
    {exit, out} = watched(clone, module, [1, 2, 2])
    assert exit == {:shutdown, 75}
    assert length(String.split(out, "the build on disk is not the one")) == 2
    for version <- [1, 2, 2], do: assert_received({:checked, ^version})
    assert_received :ticked
    refute_received :ticked
  end

  @tag scenario: "coding-loop/FR-310/S4"
  test "a build still being written holds the exit", %{clone: clone, module: module} do
    {exit, _out} = watched(clone, module, [2, 3, 3])
    assert exit == {:shutdown, 75}
    for version <- [2, 3, 3], do: assert_received({:checked, ^version})
    refute_received :ticked
  end

  @tag scenario: "coding-loop/FR-310/S4"
  test "a loop in this process holds the exit for 30 minutes at most",
       %{clone: clone, module: module} do
    Ash.create!(
      Loop,
      %{repo_root: clone, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
      action: :start
    )

    {:ok, clock} = Agent.start_link(fn -> ~U[2026-01-01 00:00:00Z] end)
    now = fn -> Agent.get_and_update(clock, &{&1, DateTime.add(&1, 10, :minute)}) end

    {exit, _out} = watched(clone, module, [2, 2, 2, 2], now: now)
    assert exit == {:shutdown, 75}
    for _ <- 1..4, do: assert_received({:checked, 2})
  end

  # guards: coding-loop/FR-310 an early wake of the watch reading one half-written build twice.
  test "the first read of the base ends the pause after a tick, never the one between checks",
       %{clone: clone, module: module} do
    first = {:beside, :first, "base"}
    {:ok, left} = Agent.start_link(fn -> [[], [], [:changed], [:changed]] end)

    check = fn ->
      stale = Agent.get_and_update(left, &List.pop_at(&1, 0))
      send(self(), first)
      if stale == [], do: [], else: [module]
    end

    tick = fn _ -> send(self(), {:ticked, System.monotonic_time(:millisecond)}) end
    from = System.monotonic_time(:millisecond)

    {exit, _out} =
      with_io(fn ->
        catch_exit(CodeIdentity.watch(clone, 60_000, tick, stale: check, recheck: 300))
      end)

    assert exit == {:shutdown, 75}
    assert_received {:ticked, _}
    assert_received {:ticked, last}
    assert last - from < 30_000
    assert System.monotonic_time(:millisecond) - last >= 300
  end

  describe "a build of the same commit made in another directory" do
    # guards: coding-loop/FR-310 a restart of the watch at every landing of a product
    # whose pin did not move: `NextBuild.swap/1` brings the same code with other paths.
    test "is the code this watch runs, and an edit in place is not", %{clone: clone} do
      module = Module.concat([CodeIdentityFixture, "Built#{System.unique_integer([:positive])}"])
      on_exit(fn -> unload(module) end)

      compiled!(clone, "here", module, 1)
      assert module.run() == {1, Path.join([clone, "here", "built.ex"])}
      assert Crashes.stale([module]) == []

      compiled!(clone, "next", module, 1)
      assert stale(module) == [module], "the path is part of the object file"
      assert Crashes.stale([module]) == []

      compiled!(clone, "here", module, 2)
      assert Crashes.stale([module]) == [module]
    end

    test "is other code when its commit is another one or unknown", %{clone: clone} do
      module = Module.concat([CodeIdentityFixture, "Built#{System.unique_integer([:positive])}"])
      on_exit(fn -> unload(module) end)

      compiled!(clone, "here", module, 1)
      assert module.run() |> elem(0) == 1
      compiled!(clone, "next", module, 2)

      assert Build.moved?(module, Build.commit())
      refute Build.moved?(module, String.duplicate("0", 40))
      refute Build.moved?(module, nil)
    end

    test "carries no directory of its own", %{clone: clone} do
      source = Build.module_info(:compile)[:source] |> to_string()
      {:ok, {_, [{~c"LitT", literals}]}} = :beam_lib.chunks(:code.which(Build), [~c"LitT"])
      refute literals =~ Path.dirname(source)
      refute File.cd!(clone, fn -> Git.commit(File.cwd!(), "HEAD") end) == Build.commit()
      assert File.cd!(clone, &Build.__mix_recompile__?/0)
      refute File.cd!(Path.dirname(source), &Build.__mix_recompile__?/0)
    end
  end

  # `module` of `dir/built.ex`, compiled from there into the clone's `ebin`.
  defp compiled!(clone, dir, module, version) do
    file = Path.join([clone, dir, "built.ex"])
    File.mkdir_p!(Path.dirname(file))

    File.write!(file, """
    defmodule #{inspect(module)} do
      def run, do: {#{version}, __ENV__.file}
    end
    """)

    code =
      "Kernel.ParallelCompiler.compile_to_path([hd(System.argv())], List.last(System.argv()))"

    {out, 0} =
      System.cmd("elixir", ["-e", code, file, ebin(clone)],
        env: Gatehouse.Tests.ChildEnv.env([]),
        stderr_to_stdout: true
      )

    out
  end

  test "a lane that exits ends the watch with its reason", %{clone: clone} do
    tick = fn _ -> send(self(), {:beside, :exit, {:shutdown, 75}}) end

    assert catch_exit(CodeIdentity.watch(clone, 60_000, tick, stale: fn -> [] end)) ==
             {:shutdown, 75}
  end

  @tag scenario: "coding-loop/FR-310/S5"
  test "a watch on the build it loaded goes on ticking", %{clone: clone, module: module} do
    tick = fn n ->
      if n == 9, do: send(self(), :stop)
      send(self(), :ticked)
      (n || 0) + 1
    end

    assert {:stop, ""} =
             with_io(fn ->
               CodeIdentity.watch(clone, 1, tick, stale: fn -> stale(module) end)
             end)

    for _ <- 1..10, do: assert_received(:ticked)
    refute_received :ticked
  end
end
