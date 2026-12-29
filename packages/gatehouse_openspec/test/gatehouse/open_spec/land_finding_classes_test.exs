defmodule Gatehouse.OpenSpec.LandFindingClassesTest do
  # protects: coding-loop/FR-10240 a landing returns a branch only on a step's verdict, never on progress, format, an archived tasks.md or a missing host helper
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Steps

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @archived "openspec/changes/archive/2026-12-06-a/tasks.md"

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    put(main, @archived, "- [ ] 1.1 a\n")
    git_init(main)
    commit(main, "Old")

    lane = Path.join([dir, "wt", "a"])
    git(main, ["worktree", "add", "-q", "-b", "lane/a", lane, "main"])
    {:ok, main: main, lane: lane}
  end

  defp show(dir, rev), do: System.cmd("git", ["show", rev], cd: dir) |> elem(0)

  @tag scenario: "coding-loop/FR-10240/S1"
  test "progress lines are never the finding; the step's verdict is" do
    out = """
    ==> gatehouse
    Compiling 369 files (.ex)
    Compiling lib/gatehouse/graph/layers.ex (it's taking more than 10s)
    Generated gatehouse app
    gatehouse: red format: lib/a.ex is not formatted
    not run: cheap red in format
    """

    assert Steps.failure(out) == {:error, "gatehouse: red format: lib/a.ex is not formatted"}

    assert Steps.failure(
             "Compiling lib/a.ex (it's taking more than 10s)\n** (CompileError) lib/a.ex:3\n"
           ) ==
             {:error, "** (CompileError) lib/a.ex:3"}
  end

  @tag scenario: "coding-loop/FR-10240/S2"
  test "a missing host helper is an environment wait, not a red" do
    out =
      "lagrange-lane-gate: line 458: /usr/local/bin/lagrange-seat-fetch: No such file or directory\n"

    assert {:wait, finding} = Steps.failure(out)
    assert finding =~ "/usr/local/bin/lagrange-seat-fetch"
    assert finding =~ "mix host.converge"
  end

  @tag scenario: "coding-loop/FR-10240/S3"
  test "a rebase conflict only in an archived change's tasks.md takes the base's side and lands",
       ctx do
    put(ctx.lane, @archived, "- [x] 1.1 a (lane)\n")
    put(ctx.lane, "a.txt", "a\n")
    commit(ctx.lane, "Tick a on the lane")

    put(ctx.main, @archived, "- [x] 1.1 a (main)\n")
    commit(ctx.main, "Tick a on main")

    assert {:ok, _} = Land.enqueue(ctx.lane, "lane/a", change: "a")
    steps = fn _step, _entry, _lane -> :ok end
    assert {:ok, [%{"outcome" => "landed"}]} = Land.run(ctx.main, steps: steps)

    assert File.read!(Path.join(ctx.main, @archived)) == "- [x] 1.1 a (main)\n"
    assert show(ctx.main, "main:a.txt") == "a\n"
  end

  @tag scenario: "coding-loop/FR-10240/S4"
  test "format runs and commits before the gate, so a format red never returns the branch", ctx do
    put(ctx.lane, "mix.exs", """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.1.0"]
    end
    """)

    put(ctx.lane, ".formatter.exs", ~s([inputs: ["*.ex"]]\n))
    put(ctx.lane, "a.ex", "defmodule A do\n      def a,   do: 1\nend\n")
    commit(ctx.lane, "Add a")

    assert :ok = Steps.format(ctx.lane)
    assert File.read!(Path.join(ctx.lane, "a.ex")) == "defmodule A do\n  def a, do: 1\nend\n"
    assert {_, 0} = System.cmd("git", ~w(diff --quiet HEAD), cd: ctx.lane)
    assert show(ctx.lane, "HEAD:a.ex") == "defmodule A do\n  def a, do: 1\nend\n"
    assert show(ctx.lane, "HEAD") =~ "Loop-Run: land"
  end
end
